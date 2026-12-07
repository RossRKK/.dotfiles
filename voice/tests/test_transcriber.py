import email.parser
import email.policy
import io
import json
import threading
import wave
from http.server import BaseHTTPRequestHandler, HTTPServer

import pytest

from agent_voice.transcriber import WhisperServer


class FakeWhisper(BaseHTTPRequestHandler):
    requests: list[dict] = []

    def do_POST(self) -> None:  # noqa: N802 - http.server's name
        body = self.rfile.read(int(self.headers["Content-Length"]))
        message = email.parser.BytesParser(policy=email.policy.HTTP).parsebytes(
            f"Content-Type: {self.headers['Content-Type']}\r\n\r\n".encode() + body
        )
        parts = {
            part.get_param("name", header="content-disposition"): part.get_payload(decode=True)
            for part in message.iter_parts()
        }
        FakeWhisper.requests.append({"path": self.path, "parts": parts})
        reply = json.dumps({"text": " Run the fishmonger tests.\n"}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(reply)))
        self.end_headers()
        self.wfile.write(reply)

    def log_message(self, format: str, *args: object) -> None:  # noqa: A002 - the base class names it
        pass


@pytest.fixture
def whisper():
    FakeWhisper.requests = []
    server = HTTPServer(("127.0.0.1", 0), FakeWhisper)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    yield WhisperServer(f"http://127.0.0.1:{server.server_address[1]}")
    server.shutdown()


def test_transcribe_posts_the_audio_as_wav_with_the_vocabulary_as_prompt(whisper):
    audio = b"\x01\x00" * 1600

    text = whisper.transcribe(audio, "fishmonger agentic")

    assert text == "Run the fishmonger tests."
    [request] = FakeWhisper.requests
    assert request["path"] == "/inference"
    assert request["parts"]["prompt"] == b"fishmonger agentic"
    assert request["parts"]["temperature"] == b"0.0"
    with wave.open(io.BytesIO(request["parts"]["file"])) as wav:
        assert (wav.getframerate(), wav.getnchannels(), wav.getsampwidth()) == (16_000, 1, 2)
        assert wav.readframes(wav.getnframes()) == audio
