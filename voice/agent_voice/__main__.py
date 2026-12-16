"""agent-voice: offline voice mode for an editor's agent chat, spoken over stdio.

Reads commands as JSON lines on stdin and writes events as JSON lines on stdout
(protocol.py); logs to stderr."""

import argparse
import logging
import queue
import shlex
import sys
import threading
import time
from collections.abc import Callable
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from .daemon import (
    CheckIdle,
    Daemon,
    Frame,
    Input,
    MicrophoneEnded,
    Spoken,
    StartTranscription,
    Transcribed,
    Transcription,
    TranscriptionFailed,
)
from .echo_canceller import EchoCanceller, EchoCancellerFailed, source_exists
from .microphone import Microphone
from .protocol import ProtocolError, State, error_event, parse_command, state_event
from .segmenter import Segmenter
from .speaker import Speaker
from .standby import SilentStream, Standby
from .synthesis import pcm16
from .transcriber import WhisperServer, start_whisper_server

log = logging.getLogger("agent_voice")


def main() -> None:
    args = _arguments()
    logging.basicConfig(stream=sys.stderr, level=logging.INFO, format="%(asctime)s %(name)s %(message)s")
    emit = _emitter()
    emit(state_event(State.LOADING))

    from pocket_tts import TTSModel
    from pysilero_vad import SileroVoiceActivityDetector

    server_process, server = start_whisper_server(args.whisper_server, args.model)
    inbox: queue.Queue[Input | None] = queue.Queue()
    # int8: over twice as fast on this CPU, and Pocket TTS measures no loss in word error rate.
    tts = TTSModel.load_model(config=args.tts_config, quantize=True)
    voice = tts.get_state_for_audio_prompt(args.voice)
    player_command = shlex.split(args.play.format(rate=tts.sample_rate))
    speaker = Speaker(
        synthesize=lambda text: pcm16(chunk.numpy() for chunk in tts.generate_audio_stream(voice, text)),
        player=player_command,
        on_finished=lambda turn: inbox.put(Spoken(turn)),
    )
    standby = Standby(SilentStream(player_command), time.monotonic, _idle_check_scheduler(inbox))
    daemon = Daemon(
        speech_probability=SileroVoiceActivityDetector(),
        segmenter=Segmenter(),
        open_microphone=_microphone_opener(
            shlex.split(args.record),
            lambda: EchoCanceller.start(
                shlex.split(args.echo_canceller),
                source_exists(shlex.split(args.list_ports), args.echo_cancelled_source),
            ),
            inbox,
        ),
        start_transcription=_transcription_starter(server, inbox),
        voice=speaker,
        standby=standby,
        emit=emit,
    )
    threading.Thread(target=_read_commands, args=(inbox, emit), daemon=True).start()
    emit(state_event(State.IDLE))
    try:
        while (item := inbox.get()) is not None:
            daemon.handle(item)
    finally:
        server_process.kill()


def _arguments() -> argparse.Namespace:
    parser = argparse.ArgumentParser(prog="agent-voice", description=__doc__)
    parser.add_argument("--whisper-server", default="whisper-server", help="whisper.cpp's server binary")
    parser.add_argument("--model", type=Path, required=True, help="a whisper.cpp ggml model")
    parser.add_argument(
        "--record",
        required=True,
        help="command writing 16 kHz 16-bit mono raw PCM to stdout from the echo-cancelled source, e.g. "
        "'pw-record --target <source> --rate 16000 --channels 1 --format s16 -'",
    )
    parser.add_argument(
        "--echo-canceller",
        required=True,
        help="command running the sound server's echo cancelling until killed, e.g. 'pipewire -c echo-cancel.conf'",
    )
    parser.add_argument(
        "--echo-cancelled-source", required=True, help="the source it makes: the mic with the speakers taken out"
    )
    parser.add_argument(
        "--list-ports", required=True, help="command listing output ports as node:port lines, e.g. 'pw-link --output'"
    )
    parser.add_argument(
        "--tts-config", type=Path, required=True, help="a Pocket TTS model config, its weights' paths local"
    )
    parser.add_argument("--voice", type=Path, required=True, help="a Pocket TTS voice's exported .safetensors")
    parser.add_argument(
        "--play",
        required=True,
        help="command playing 16-bit mono raw PCM from stdin at {rate} Hz, e.g. 'pw-play --rate {rate} "
        "--channels 1 --format s16 -'; two run at once, one playing silence to keep the speakers awake",
    )
    return parser.parse_args()


def _emitter() -> Callable[[str], None]:
    lock = threading.Lock()

    def emit(line: str) -> None:
        with lock:
            sys.stdout.write(line + "\n")
            sys.stdout.flush()

    return emit


def _read_commands(inbox: "queue.Queue[Input | None]", emit: Callable[[str], None]) -> None:
    for line in sys.stdin:
        try:
            inbox.put(parse_command(line))
        except ProtocolError as error:
            emit(error_event(str(error)))
    # The editor closing stdin is the daemon's end.
    inbox.put(None)


def _microphone_opener(
    command: list[str], start_echo_canceller: Callable[[], EchoCanceller], inbox: "queue.Queue[Input | None]"
) -> Callable[[int], Callable[[], None]]:
    def open_microphone(session: int) -> Callable[[], None]:
        try:
            canceller = start_echo_canceller()
        except EchoCancellerFailed as error:
            inbox.put(MicrophoneEnded(session, str(error)))
            return lambda: None
        microphone = Microphone.open(command)

        def record() -> None:
            for frame in microphone.frames():
                inbox.put(Frame(session, frame))
            # The recorder may have ended on its own, when nothing else would stop the canceller.
            canceller.stop()
            # After a close too; the daemon drops it then, as the session is over.
            inbox.put(MicrophoneEnded(session, microphone.why_ended()))

        def close() -> None:
            microphone.close()
            canceller.stop()

        threading.Thread(target=record, daemon=True).start()
        return close

    return open_microphone


def _idle_check_scheduler(inbox: "queue.Queue[Input | None]") -> Callable[[float], None]:
    def schedule_check(seconds: float) -> None:
        timer = threading.Timer(seconds, inbox.put, [CheckIdle()])
        # It mustn't keep the daemon from exiting once the editor has gone.
        timer.daemon = True
        timer.start()

    return schedule_check


def _transcription_starter(server: WhisperServer, inbox: "queue.Queue[Input | None]") -> StartTranscription:
    # One at a time, so utterances arrive in the order they were spoken.
    worker = ThreadPoolExecutor(max_workers=1)

    def transcribe(job: Transcription) -> None:
        try:
            inbox.put(Transcribed(job, server.transcribe(job.audio, job.vocabulary)))
        except Exception as error:  # noqa: BLE001 - any failure is reported, the daemon carries on
            log.exception("transcription failed")
            inbox.put(TranscriptionFailed(job, str(error)))

    def start(job: Transcription) -> None:
        worker.submit(transcribe, job)

    return start


if __name__ == "__main__":
    main()
