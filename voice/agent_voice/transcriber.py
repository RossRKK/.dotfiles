"""Speech to text through whisper.cpp's server, which keeps the model loaded between utterances."""

import io
import json
import logging
import math
import socket
import subprocess
import time
import urllib.request
import uuid
import wave
from dataclasses import dataclass
from pathlib import Path

from .segmenter import SAMPLE_RATE

log = logging.getLogger(__name__)

# Loading large-v3-turbo onto a GPU takes seconds; on a CPU, longer.
READY_TIMEOUT_SECONDS = 120

# Whisper's encoder reads 30 s of audio as 1500 positions, padding shorter audio with silence.
WINDOW_POSITIONS = 1500
POSITIONS_PER_SECOND = WINDOW_POSITIONS / 30
# Each window size whisper.cpp hasn't run yet costs a graph rebuild, so sizes come in a few steps.
WINDOW_STEP_POSITIONS = 256
# Kept past the audio's end, so the encoder sees where speech stops.
WINDOW_MARGIN_SECONDS = 0.5


@dataclass(frozen=True)
class WhisperServer:
    url: str

    def transcribe(self, audio: bytes, vocabulary: str) -> str:
        """The text spoken in 16 kHz 16-bit mono `audio`, spelled as `vocabulary` suggests."""
        fields = {
            "response_format": "json",
            "temperature": "0.0",
            "no_timestamps": "true",
            # Whisper reads the prompt as preceding text, so names in it are spelled the same way.
            "prompt": vocabulary,
            # Encoding only the window the audio needs, not 30 s, is most of a short utterance's time.
            "audio_ctx": str(encoder_window(len(audio) // 2 / SAMPLE_RATE)),
        }
        body, content_type = _multipart(fields, ("file", "speech.wav", _wav(audio)))
        request = urllib.request.Request(
            f"{self.url}/inference", data=body, headers={"Content-Type": content_type}, method="POST"
        )
        with urllib.request.urlopen(request) as response:
            return json.load(response)["text"].strip()


def encoder_window(seconds: float) -> int:
    """whisper.cpp's audio_ctx for `seconds` of audio: the positions it covers, 0 for the whole window."""
    needed = math.ceil((seconds + WINDOW_MARGIN_SECONDS) * POSITIONS_PER_SECOND)
    stepped = math.ceil(needed / WINDOW_STEP_POSITIONS) * WINDOW_STEP_POSITIONS
    return stepped if stepped < WINDOW_POSITIONS else 0


def start_whisper_server(binary: str, model: Path, threads: int) -> tuple[subprocess.Popen[bytes], WhisperServer]:
    """Run whisper-server with `model` on a free local port, returning once it accepts connections."""
    port = _free_port()
    process = subprocess.Popen(
        [binary, "--model", str(model), "--host", "127.0.0.1", "--port", str(port), "--no-timestamps"]
        + ["--threads", str(threads)],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    log.info("whisper-server pid %d loading %s on port %d", process.pid, model, port)
    _wait_until_listening(process, port)
    return process, WhisperServer(f"http://127.0.0.1:{port}")


def _wait_until_listening(process: subprocess.Popen[bytes], port: int) -> None:
    # It prints its readiness to a block-buffered stdout, so connecting is the only signal.
    deadline = time.monotonic() + READY_TIMEOUT_SECONDS
    while time.monotonic() < deadline:
        if process.poll() is not None:
            raise RuntimeError(f"whisper-server exited with {process.returncode} while loading")
        try:
            socket.create_connection(("127.0.0.1", port), timeout=1).close()
            return
        except OSError:
            time.sleep(0.1)
    process.kill()
    raise RuntimeError(f"whisper-server not listening after {READY_TIMEOUT_SECONDS}s")


def _free_port() -> int:
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def _wav(audio: bytes) -> bytes:
    buffer = io.BytesIO()
    with wave.open(buffer, "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(SAMPLE_RATE)
        out.writeframes(audio)
    return buffer.getvalue()


def _multipart(fields: dict[str, str], file: tuple[str, str, bytes]) -> tuple[bytes, str]:
    boundary = uuid.uuid4().hex
    parts = [
        f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode()
        for name, value in fields.items()
    ]
    name, filename, content = file
    parts.append(
        f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"; filename="{filename}"\r\n'
        f"Content-Type: audio/wav\r\n\r\n".encode()
        + content
        + b"\r\n"
    )
    parts.append(f"--{boundary}--\r\n".encode())
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"
