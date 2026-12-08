import os
import sys
import threading

from agent_voice.standby import SilentStream, Standby

IDLE = 60.0
WAIT_SECONDS = 10


class FakeSilence:
    def __init__(self) -> None:
        self.playing = False
        self.starts = 0

    def play(self) -> None:
        if not self.playing:
            self.playing = True
            self.starts += 1

    def stop(self) -> None:
        assert self.playing
        self.playing = False


class Harness:
    def __init__(self) -> None:
        self.now = 0.0
        self.due: list[float] = []
        self.silence = FakeSilence()
        self.standby = Standby(
            self.silence, lambda: self.now, lambda seconds: self.due.append(self.now + seconds), IDLE
        )

    def check_when_due(self) -> None:
        self.now = self.due.pop(0)
        self.standby.sleep_if_idle()


def test_needed_the_speakers_wake_and_sleep_once_idle():
    harness = Harness()
    harness.standby.keep_awake()
    assert harness.silence.playing
    assert harness.due == [harness.now + IDLE]

    harness.check_when_due()
    assert not harness.silence.playing
    assert harness.due == []


def test_needed_again_they_stay_awake_till_idle_from_then():
    harness = Harness()
    harness.standby.keep_awake()
    harness.now = 45.0
    harness.standby.keep_awake()
    assert harness.due == [IDLE]

    harness.check_when_due()
    assert harness.silence.playing
    assert harness.due == [105.0]

    harness.check_when_due()
    assert not harness.silence.playing
    assert harness.silence.starts == 1


def test_needed_after_sleeping_they_wake_again():
    harness = Harness()
    harness.standby.keep_awake()
    harness.check_when_due()
    harness.now += 600
    harness.standby.keep_awake()

    assert harness.silence.playing
    assert harness.silence.starts == 2
    assert harness.due == [harness.now + IDLE]


def test_the_silent_stream_plays_zeros_until_stopped(tmp_path):
    heard = tmp_path / "heard"
    os.mkfifo(heard)
    # Writes the first 64 bytes it gets to `heard`, then keeps reading so it is still running when stopped.
    player_command = [
        sys.executable,
        "-c",
        f"import sys; open({str(heard)!r}, 'wb').write(sys.stdin.buffer.read(64)); sys.stdin.buffer.read()",
    ]
    got: list[bytes] = []
    reader = threading.Thread(target=lambda: got.append(heard.read_bytes()), daemon=True)
    reader.start()

    stream = SilentStream(player_command)
    stream.play()
    reader.join(WAIT_SECONDS)
    stream.stop()

    assert got == [bytes(64)]


def test_a_silent_stream_whose_player_cannot_start_logs_it_and_carries_on(tmp_path, caplog):
    stream = SilentStream([str(tmp_path / "no-such-player")])
    stream.play()
    stream.stop()

    assert "silence player didn't start" in caplog.text


def test_a_silence_player_that_went_is_started_again_when_the_speakers_are_needed(tmp_path):
    started = tmp_path / "started"
    # Counts its starts, then exits at once.
    player_command = [sys.executable, "-c", f"open({str(started)!r}, 'a').write('x')"]
    stream = SilentStream(player_command)
    stream.play()
    stream._player.wait()
    stream.play()
    stream._player.wait()
    stream.stop()

    assert started.read_text() == "xx"


def test_kept_awake_again_the_silence_is_played_again_in_case_it_went():
    harness = Harness()
    harness.standby.keep_awake()
    harness.silence.playing = False
    harness.standby.keep_awake()

    assert harness.silence.starts == 2
    assert len(harness.due) == 1
