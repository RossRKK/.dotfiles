import json

import pytest

from agent_voice.daemon import (
    CheckIdle,
    Daemon,
    Echo,
    Frame,
    MicrophoneEnded,
    Purpose,
    Spoken,
    Transcribed,
    Transcription,
    TranscriptionFailed,
)
from agent_voice.protocol import Hush, Listen, Speak, Stop, Wake
from agent_voice.segmenter import FRAME_BYTES, FRAME_SECONDS, Segmenter, Settings

SETTINGS = Settings(threshold=0.5, end_silence_seconds=0.064, min_speech_seconds=0.032, pre_roll_seconds=0.032)
VOICED = b"\x01" * FRAME_BYTES
SILENT = b"\x00" * FRAME_BYTES
PARTIAL_EVERY_FRAMES = 3


class FakeVoice:
    def __init__(self) -> None:
        self.said: list[str] = []
        self.turn = 0
        self.hushed = 0

    def say(self, text: str) -> int:
        self.said.append(text)
        return self.turn

    def hush(self) -> None:
        self.hushed += 1
        self.turn += 1


class FakeStandby:
    def __init__(self) -> None:
        self.kept_awake = 0
        self.checked = 0

    def keep_awake(self) -> None:
        self.kept_awake += 1

    def sleep_if_idle(self) -> None:
        self.checked += 1


class Harness:
    def __init__(self, echo: Echo = Echo.MUTED) -> None:
        self.events: list[dict] = []
        self.opened: list[int] = []
        self.closed: list[int] = []
        self.jobs: list[Transcription] = []
        self.voice = FakeVoice()
        self.standby = FakeStandby()
        self.daemon = Daemon(
            speech_probability=lambda audio: 1.0 if audio == VOICED else 0.0,
            segmenter=Segmenter(SETTINGS),
            open_microphone=self._open,
            start_transcription=self.jobs.append,
            voice=self.voice,
            standby=self.standby,
            echo=echo,
            emit=lambda line: self.events.append(json.loads(line)),
            partial_every_seconds=PARTIAL_EVERY_FRAMES * FRAME_SECONDS,
        )

    def _open(self, session: int):
        self.opened.append(session)
        return lambda: self.closed.append(session)

    def states(self) -> list[str]:
        return [event["state"] for event in self.events if event["type"] == "state"]

    def of_type(self, kind: str) -> list[str]:
        return [event["text"] for event in self.events if event["type"] == kind]

    def frames(self, session: int, *audio: bytes) -> None:
        for frame in audio:
            self.daemon.handle(Frame(session, frame))

    def speak(self, session: int) -> None:
        self.frames(session, VOICED, SILENT, SILENT)

    def jobs_for(self, purpose: Purpose) -> list[Transcription]:
        return [job for job in self.jobs if job.purpose == purpose]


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
    assert harness.jobs == [Transcription(1, 1, Purpose.FINAL, VOICED, "fishmonger")]
    assert harness.states() == ["listening", "hearing", "transcribing"]


def test_a_transcript_is_sent_as_an_utterance(harness):
    harness.daemon.handle(Listen(""))
    harness.speak(1)
    harness.daemon.handle(Transcribed(harness.jobs[-1], "run the tests"))
    assert harness.of_type("utterance") == ["run the tests"]
    assert harness.states()[-1] == "listening"


def test_an_empty_transcript_sends_nothing(harness):
    harness.daemon.handle(Listen(""))
    harness.speak(1)
    harness.daemon.handle(Transcribed(harness.jobs[-1], ""))
    assert harness.of_type("utterance") == []


def test_still_speaking_when_a_transcript_arrives_is_hearing(harness):
    harness.daemon.handle(Listen(""))
    harness.speak(1)
    harness.frames(1, VOICED)
    harness.daemon.handle(Transcribed(harness.jobs[0], "one"))
    assert harness.states()[-1] == "hearing"


def test_stop_closes_the_microphone_and_drops_what_it_still_delivers(harness):
    harness.daemon.handle(Listen(""))
    harness.speak(1)
    harness.daemon.handle(Stop())
    harness.daemon.handle(Transcribed(harness.jobs[-1], "too late"))
    harness.frames(1, VOICED)
    assert harness.closed == [1]
    assert harness.states()[-1] == "idle"
    assert harness.of_type("utterance") == []


def test_listening_again_is_a_new_session(harness):
    harness.daemon.handle(Listen(""))
    harness.speak(1)
    harness.daemon.handle(Stop())
    harness.daemon.handle(Listen(""))
    harness.daemon.handle(Transcribed(harness.jobs[-1], "from the old microphone"))
    assert harness.opened == [1, 2]
    assert harness.of_type("utterance") == []


def test_a_failed_transcription_is_reported_and_listening_carries_on(harness):
    harness.daemon.handle(Listen(""))
    harness.speak(1)
    harness.daemon.handle(TranscriptionFailed(harness.jobs[-1], "connection refused"))
    assert {"type": "error", "message": "transcription failed: connection refused"} in harness.events
    assert harness.states()[-1] == "listening"


def test_speech_going_on_is_transcribed_as_it_goes_and_shown(harness):
    harness.daemon.handle(Listen("calm-otter"))
    harness.frames(1, *[VOICED] * (1 + PARTIAL_EVERY_FRAMES))
    [partial] = harness.jobs_for(Purpose.PARTIAL)
    assert partial == Transcription(1, 1, Purpose.PARTIAL, VOICED * (1 + PARTIAL_EVERY_FRAMES), "calm-otter")

    harness.daemon.handle(Transcribed(partial, "run the"))
    assert harness.of_type("partial") == ["run the"]


def test_one_partial_at_a_time(harness):
    harness.daemon.handle(Listen(""))
    harness.frames(1, *[VOICED] * (1 + 3 * PARTIAL_EVERY_FRAMES))
    assert len(harness.jobs_for(Purpose.PARTIAL)) == 1

    harness.daemon.handle(Transcribed(harness.jobs[0], "run"))
    harness.frames(1, *[VOICED] * PARTIAL_EVERY_FRAMES)
    assert len(harness.jobs_for(Purpose.PARTIAL)) == 2


def test_a_partial_of_an_utterance_already_ended_is_not_shown(harness):
    harness.daemon.handle(Listen(""))
    harness.frames(1, *[VOICED] * (1 + PARTIAL_EVERY_FRAMES), SILENT, SILENT)
    harness.daemon.handle(Transcribed(harness.jobs_for(Purpose.PARTIAL)[0], "stale"))
    assert harness.of_type("partial") == []


def test_a_failed_partial_is_not_an_error(harness):
    harness.daemon.handle(Listen(""))
    harness.frames(1, *[VOICED] * (1 + PARTIAL_EVERY_FRAMES))
    harness.daemon.handle(TranscriptionFailed(harness.jobs[0], "busy"))
    assert [event for event in harness.events if event["type"] == "error"] == []
    harness.frames(1, *[VOICED] * PARTIAL_EVERY_FRAMES)
    assert len(harness.jobs_for(Purpose.PARTIAL)) == 2


def test_speaking_mutes_the_microphone_until_all_is_said(harness):
    harness.daemon.handle(Listen(""))
    harness.daemon.handle(Speak("Done. "))
    harness.daemon.handle(Speak("The tests pass."))
    harness.speak(1)
    assert harness.voice.said == ["Done. ", "The tests pass."]
    assert harness.jobs == []
    assert harness.states() == ["listening", "speaking"]

    harness.daemon.handle(Spoken(0))
    harness.speak(1)
    assert len(harness.jobs) == 1
    assert harness.states()[1:3] == ["speaking", "listening"]


def test_what_the_microphone_caught_while_speaking_is_dropped(harness):
    harness.daemon.handle(Listen(""))
    harness.frames(1, VOICED)
    harness.daemon.handle(Speak("Done."))
    harness.daemon.handle(Spoken(0))
    harness.frames(1, SILENT, SILENT)
    assert harness.jobs == []


def test_hush_stops_speaking_and_listens(harness):
    harness.daemon.handle(Listen(""))
    harness.daemon.handle(Speak("Done."))
    harness.daemon.handle(Hush())
    assert harness.voice.hushed == 1
    assert harness.states()[-1] == "listening"

    harness.daemon.handle(Spoken(0))
    assert harness.states().count("listening") == 2


def test_a_transcript_arriving_while_speaking_keeps_it_speaking(harness):
    harness.daemon.handle(Listen(""))
    harness.speak(1)
    harness.daemon.handle(Speak("On it."))
    harness.daemon.handle(Transcribed(harness.jobs[-1], "and the lint"))
    assert harness.states()[-1] == "speaking"


def test_stop_stops_listening_and_leaves_it_speaking(harness):
    harness.daemon.handle(Listen(""))
    harness.daemon.handle(Speak("Done."))
    harness.daemon.handle(Stop())
    assert harness.voice.hushed == 0
    assert harness.states()[-1] == "speaking"

    harness.daemon.handle(Spoken(0))
    assert harness.states()[-1] == "idle"


@pytest.fixture
def cancelling() -> Harness:
    return Harness(Echo.CANCELLED)


def test_with_echo_cancelled_talking_over_it_hushes_it_and_is_heard(cancelling):
    cancelling.daemon.handle(Listen(""))
    cancelling.daemon.handle(Speak("Here is a long answer."))
    cancelling.speak(1)
    assert cancelling.voice.hushed == 1
    assert len(cancelling.jobs) == 1
    assert cancelling.states() == ["listening", "speaking", "hearing", "transcribing"]


def test_with_echo_cancelled_speech_going_on_when_it_finishes_is_kept(cancelling):
    cancelling.daemon.handle(Listen(""))
    cancelling.daemon.handle(Speak("Done."))
    cancelling.frames(1, VOICED)
    cancelling.daemon.handle(Spoken(1))
    cancelling.frames(1, SILENT, SILENT)
    assert len(cancelling.jobs) == 1


def test_a_microphone_that_ends_on_its_own_stops_listening_and_says_why(harness):
    harness.daemon.handle(Listen(""))
    harness.daemon.handle(MicrophoneEnded(1, "its recorder exited 1: gone"))
    assert [e for e in harness.events if e["type"] == "stopped_listening"] == [
        {"type": "stopped_listening", "reason": "its recorder exited 1: gone"}
    ]
    assert harness.states()[-1] == "idle"

    harness.daemon.handle(Listen(""))
    assert harness.opened == [1, 2]


def test_the_end_of_a_microphone_it_closed_is_not_news(harness):
    harness.daemon.handle(Listen(""))
    harness.daemon.handle(Stop())
    harness.daemon.handle(MicrophoneEnded(1, "its recorder exited -9: "))
    assert [e for e in harness.events if e["type"] == "stopped_listening"] == []


def test_waking_saying_and_having_said_each_keep_the_speakers_awake(harness):
    harness.daemon.handle(Wake())
    harness.daemon.handle(Speak("Done."))
    assert harness.standby.kept_awake == 2

    harness.daemon.handle(Spoken(0))
    assert harness.standby.kept_awake == 3


def test_a_hushed_turn_ending_does_not_keep_them_awake(harness):
    harness.daemon.handle(Speak("Done."))
    harness.daemon.handle(Hush())
    harness.daemon.handle(Spoken(0))
    assert harness.standby.kept_awake == 1


def test_idle_checks_go_to_the_standby(harness):
    harness.daemon.handle(CheckIdle())
    assert harness.standby.checked == 1
    assert harness.standby.kept_awake == 0


def test_an_idle_check_while_speaking_keeps_the_speakers_awake(harness):
    harness.daemon.handle(Speak("A long answer."))
    harness.daemon.handle(CheckIdle())
    assert harness.standby.kept_awake == 2
    assert harness.standby.checked == 1
