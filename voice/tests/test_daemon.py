import json

import pytest

from agent_voice.daemon import Daemon, Frame, Transcribed, TranscriptionFailed
from agent_voice.protocol import Listen, Stop
from agent_voice.segmenter import FRAME_BYTES, Segmenter, Settings

SETTINGS = Settings(threshold=0.5, end_silence_seconds=0.064, min_speech_seconds=0.032, pre_roll_seconds=0.032)
VOICED = b"\x01" * FRAME_BYTES
SILENT = b"\x00" * FRAME_BYTES


class Harness:
    def __init__(self) -> None:
        self.events: list[dict] = []
        self.opened: list[int] = []
        self.closed: list[int] = []
        self.transcriptions: list[tuple[int, bytes, str]] = []
        self.daemon = Daemon(
            speech_probability=lambda audio: 1.0 if audio == VOICED else 0.0,
            segmenter=Segmenter(SETTINGS),
            open_microphone=self._open,
            start_transcription=lambda *job: self.transcriptions.append(job),
            emit=lambda line: self.events.append(json.loads(line)),
        )

    def _open(self, session: int):
        self.opened.append(session)
        return lambda: self.closed.append(session)

    def states(self) -> list[str]:
        return [event["state"] for event in self.events if event["type"] == "state"]

    def speak(self, session: int) -> None:
        for audio in [VOICED, SILENT, SILENT]:
            self.daemon.handle(Frame(session, audio))


@pytest.fixture
def harness() -> Harness:
    return Harness()


def test_listen_opens_the_microphone_once(harness):
    harness.daemon.handle(Listen("fishmonger"))
    harness.daemon.handle(Listen("fishmonger agentic"))
    assert harness.opened == [1]
    assert harness.states() == ["listening"]


def test_an_utterance_is_transcribed_with_the_latest_vocabulary(harness):
    harness.daemon.handle(Listen("old"))
    harness.daemon.handle(Listen("fishmonger"))
    harness.speak(1)
    assert harness.transcriptions == [(1, VOICED, "fishmonger")]
    assert harness.states() == ["listening", "hearing", "transcribing"]


def test_a_transcript_is_sent_as_an_utterance(harness):
    harness.daemon.handle(Listen(""))
    harness.speak(1)
    harness.daemon.handle(Transcribed(1, "run the tests"))
    assert {"type": "utterance", "text": "run the tests"} in harness.events
    assert harness.states()[-1] == "listening"


def test_an_empty_transcript_sends_nothing(harness):
    harness.daemon.handle(Listen(""))
    harness.speak(1)
    harness.daemon.handle(Transcribed(1, ""))
    assert not [event for event in harness.events if event["type"] == "utterance"]


def test_still_speaking_when_a_transcript_arrives_is_hearing(harness):
    harness.daemon.handle(Listen(""))
    harness.speak(1)
    harness.daemon.handle(Frame(1, VOICED))
    harness.daemon.handle(Transcribed(1, "one"))
    assert harness.states()[-1] == "hearing"


def test_stop_closes_the_microphone_and_drops_what_it_still_delivers(harness):
    harness.daemon.handle(Listen(""))
    harness.speak(1)
    harness.daemon.handle(Stop())
    harness.daemon.handle(Transcribed(1, "too late"))
    harness.daemon.handle(Frame(1, VOICED))
    assert harness.closed == [1]
    assert harness.states()[-1] == "idle"
    assert not [event for event in harness.events if event["type"] == "utterance"]


def test_listening_again_is_a_new_session(harness):
    harness.daemon.handle(Listen(""))
    harness.daemon.handle(Stop())
    harness.daemon.handle(Listen(""))
    harness.daemon.handle(Transcribed(1, "from the old microphone"))
    assert harness.opened == [1, 2]
    assert not [event for event in harness.events if event["type"] == "utterance"]


def test_a_failed_transcription_is_reported_and_listening_carries_on(harness):
    harness.daemon.handle(Listen(""))
    harness.speak(1)
    harness.daemon.handle(TranscriptionFailed(1, "connection refused"))
    assert {"type": "error", "message": "transcription failed: connection refused"} in harness.events
    assert harness.states()[-1] == "listening"
