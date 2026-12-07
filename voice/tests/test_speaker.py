import sys
import threading
from pathlib import Path

from agent_voice.speaker import Speaker

WAIT_SECONDS = 10


def recorder(out: Path) -> list[str]:
    """A player that writes what it is given to `out`, one file per run."""
    code = (
        "import sys, pathlib, itertools\n"
        f"base = pathlib.Path({str(out)!r})\n"
        "path = next(p for p in (base.with_suffix(f'.{i}') for i in itertools.count()) if not p.exists())\n"
        "path.write_bytes(sys.stdin.buffer.read())\n"
    )
    return [sys.executable, "-c", code]


class Finished:
    def __init__(self) -> None:
        self.turns: list[int] = []
        self._event = threading.Event()

    def __call__(self, turn: int) -> None:
        self.turns.append(turn)
        self._event.set()

    def wait(self) -> None:
        assert self._event.wait(WAIT_SECONDS)
        self._event.clear()


def played(out: Path) -> list[bytes]:
    return [path.read_bytes() for path in sorted(out.parent.glob(out.name + ".*"))]


def test_sentences_said_together_play_as_one_stream_in_order(tmp_path):
    out = tmp_path / "played"
    finished = Finished()
    gate = threading.Event()

    def synthesize(text: str):
        gate.wait(WAIT_SECONDS)
        yield text.encode()

    speaker = Speaker(synthesize, recorder(out), finished)
    turn = speaker.say("one. ")
    speaker.say("two. ")
    speaker.say("three.")
    gate.set()
    finished.wait()

    assert played(out) == [b"one. two. three."]
    assert finished.turns == [turn]


def test_hush_stops_the_turn_and_drops_what_waits(tmp_path):
    out = tmp_path / "played"
    finished = Finished()
    started, release = threading.Event(), threading.Event()

    def synthesize(text: str):
        yield text.encode()
        started.set()
        release.wait(WAIT_SECONDS)
        yield b" more"

    speaker = Speaker(synthesize, recorder(out), finished)
    first = speaker.say("first")
    speaker.say("never")
    assert started.wait(WAIT_SECONDS)
    speaker.hush()
    release.set()
    finished.wait()

    assert finished.turns == [first]
    assert b"never" not in b"".join(played(out))

    second = speaker.say("again")
    finished.wait()
    assert second == first + 1
    assert finished.turns == [first, second]
