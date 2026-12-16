import sys

import pytest

from agent_voice.echo_canceller import EchoCanceller, EchoCancellerFailed, source_exists

RUNS_UNTIL_KILLED = [sys.executable, "-c", "import time; time.sleep(60)"]


def becomes_true_after(calls: int):
    seen = []

    def check() -> bool:
        seen.append(None)
        return len(seen) > calls

    return check


def test_start_returns_once_its_source_exists_and_stop_ends_it():
    canceller = EchoCanceller.start(RUNS_UNTIL_KILLED, becomes_true_after(2))
    assert canceller._process.poll() is None
    canceller.stop()
    assert canceller._process.poll() is not None
    canceller.stop()


def test_a_canceller_that_exits_before_its_source_exists_says_why():
    failing = [sys.executable, "-c", "import sys; sys.stderr.write('no echo-cancel module'); sys.exit(3)"]
    with pytest.raises(EchoCancellerFailed, match="exited 3: no echo-cancel module"):
        EchoCanceller.start(failing, lambda: False)


def test_a_source_that_never_appears_stops_the_canceller():
    with pytest.raises(EchoCancellerFailed, match="wasn't there"):
        EchoCanceller.start(RUNS_UNTIL_KILLED, lambda: False, timeout=0)


def test_the_source_exists_when_it_lists_a_port():
    ports = [sys.executable, "-c", "print('other:capture_FL'); print('ec-source:capture_FL')"]
    assert source_exists(ports, "ec-source")()
    assert not source_exists(ports, "ec")()
