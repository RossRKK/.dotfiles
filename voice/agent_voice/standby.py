"""Silence played so a Bluetooth headset doesn't sleep and clip the start of a reply."""

import logging
import subprocess
import threading
from collections.abc import Callable
from typing import Protocol

log = logging.getLogger(__name__)

# A quick back-and-forth stays awake, without draining the headset between conversations.
IDLE_SECONDS = 60.0


class Silence(Protocol):
    def play(self) -> None:
        """Play silence unless it is playing already."""
        ...

    def stop(self) -> None: ...


class Standby:
    def __init__(
        self,
        silence: Silence,
        clock: Callable[[], float],
        schedule_check: Callable[[float], None],
        idle_seconds: float = IDLE_SECONDS,
    ) -> None:
        self._silence = silence
        self._clock = clock
        self._schedule_check = schedule_check
        self._idle_seconds = idle_seconds
        # When the speakers were last needed; None while they are let sleep.
        self._last_needed: float | None = None

    def keep_awake(self) -> None:
        # Every time, as the player may have gone since: the speakers it played to removed, say.
        self._silence.play()
        if self._last_needed is None:
            self._schedule_check(self._idle_seconds)
        self._last_needed = self._clock()

    def sleep_if_idle(self) -> None:
        if self._last_needed is None:
            return
        left = self._last_needed + self._idle_seconds - self._clock()
        if left > 0:
            self._schedule_check(left)
        else:
            self._silence.stop()
            self._last_needed = None


class SilentStream:
    """Silence fed through a pipe, so the player ends when the daemon does."""

    def __init__(self, player_command: list[str]) -> None:
        self._player_command = player_command
        self._player: subprocess.Popen[bytes] | None = None

    def play(self) -> None:
        if self._player is not None and self._player.poll() is None:
            return
        self.stop()
        try:
            self._player = subprocess.Popen(
                self._player_command, stdin=subprocess.PIPE, stderr=subprocess.DEVNULL, bufsize=0
            )
        except OSError:
            # Keeping the speakers awake is a nicety: it mustn't take listening down with it.
            log.exception("silence player didn't start")
            return
        threading.Thread(target=_feed, args=(self._player,), daemon=True).start()

    def stop(self) -> None:
        if self._player is None:
            return
        if self._player.poll() is not None:
            log.warning("silence player exited %d", self._player.returncode)
        self._player.kill()
        self._player.wait()
        self._player = None


def _feed(player: subprocess.Popen[bytes]) -> None:
    """A full pipe blocks each write, pacing the loop to the player."""
    assert player.stdin is not None
    zeros = bytes(4096)
    try:
        while True:
            player.stdin.write(zeros)
    except OSError:
        # The player was stopped, or failed: stop says which.
        pass
    finally:
        try:
            player.stdin.close()
        except OSError:
            pass
