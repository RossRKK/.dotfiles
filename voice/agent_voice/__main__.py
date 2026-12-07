"""agent-voice: offline voice mode for an editor's agent chat, spoken over stdio.

Reads commands as JSON lines on stdin and writes events as JSON lines on stdout
(protocol.py); logs to stderr."""

import argparse
import logging
import queue
import shlex
import sys
import threading
from collections.abc import Callable
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from .daemon import Daemon, Frame, Input, Transcribed, TranscriptionFailed
from .microphone import Microphone
from .protocol import ProtocolError, State, error_event, parse_command, state_event
from .segmenter import Segmenter
from .transcriber import WhisperServer, start_whisper_server

log = logging.getLogger("agent_voice")


def main() -> None:
    args = _arguments()
    logging.basicConfig(stream=sys.stderr, level=logging.INFO, format="%(asctime)s %(name)s %(message)s")
    emit = _emitter()
    emit(state_event(State.LOADING))

    from pysilero_vad import SileroVoiceActivityDetector

    server_process, server = start_whisper_server(args.whisper_server, args.model)
    inbox: queue.Queue[Input | None] = queue.Queue()
    daemon = Daemon(
        speech_probability=SileroVoiceActivityDetector(),
        segmenter=Segmenter(),
        open_microphone=_microphone_opener(shlex.split(args.record), inbox),
        start_transcription=_transcription_starter(server, inbox),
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
        help="command writing 16 kHz 16-bit mono raw PCM to stdout, e.g. 'pw-record --rate 16000 "
        "--channels 1 --format s16 -'",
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


def _microphone_opener(command: list[str], inbox: "queue.Queue[Input | None]") -> Callable[[int], Callable[[], None]]:
    def open_microphone(session: int) -> Callable[[], None]:
        microphone = Microphone.open(command)

        def record() -> None:
            for frame in microphone.frames():
                inbox.put(Frame(session, frame))

        threading.Thread(target=record, daemon=True).start()
        return microphone.close

    return open_microphone


def _transcription_starter(
    server: WhisperServer, inbox: "queue.Queue[Input | None]"
) -> Callable[[int, bytes, str], None]:
    # One at a time, so utterances arrive in the order they were spoken.
    worker = ThreadPoolExecutor(max_workers=1)

    def transcribe(session: int, audio: bytes, vocabulary: str) -> None:
        try:
            inbox.put(Transcribed(session, server.transcribe(audio, vocabulary)))
        except Exception as error:  # noqa: BLE001 - any failure is reported, the daemon carries on
            log.exception("transcription failed")
            inbox.put(TranscriptionFailed(session, str(error)))

    def start(session: int, audio: bytes, vocabulary: str) -> None:
        worker.submit(transcribe, session, audio, vocabulary)

    return start


if __name__ == "__main__":
    main()
