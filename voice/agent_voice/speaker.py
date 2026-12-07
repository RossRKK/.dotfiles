"""Text to speech: sentences synthesised one after another and played as one stream until
none are waiting, on a thread of their own so the microphone is never held up."""

import logging
import queue
import subprocess
import threading
from collections.abc import Callable, Iterator

log = logging.getLogger(__name__)

# Synthesises text into chunks of 16-bit mono PCM at the player's rate.
Synthesize = Callable[[str], Iterator[bytes]]


class Speaker:
    def __init__(self, synthesize: Synthesize, player: list[str], on_finished: Callable[[int], None]) -> None:
        """`on_finished` is called with the turn's number once all it was given has been played or hushed."""
        self._synthesize = synthesize
        self._player = player
        self._on_finished = on_finished
        self._sentences: queue.Queue[tuple[int, str]] = queue.Queue()
        self._lock = threading.Lock()
        self._turn = 0
        self._playing: subprocess.Popen[bytes] | None = None
        threading.Thread(target=self._run, daemon=True).start()

    def say(self, text: str) -> int:
        """Queue `text` after what is already being said; returns the turn it is part of."""
        with self._lock:
            self._sentences.put((self._turn, text))
            return self._turn

    def hush(self) -> None:
        """Stop speaking now and drop what is waiting; what is said next is a new turn."""
        with self._lock:
            self._turn += 1
            while not self._sentences.empty():
                self._sentences.get_nowait()
            if self._playing is not None:
                self._playing.kill()

    def _run(self) -> None:
        carried: tuple[int, str] | None = None
        while True:
            turn, text = carried or self._sentences.get()
            with self._lock:
                if turn != self._turn:
                    carried = None
                    continue
                self._playing = subprocess.Popen(self._player, stdin=subprocess.PIPE, stderr=subprocess.DEVNULL)
            carried = self._play_turn(turn, text, self._playing)

    def _play_turn(self, turn: int, text: str, player: subprocess.Popen[bytes]) -> tuple[int, str] | None:
        """Play `turn` from `text` on until nothing of it is waiting; returns a later turn's sentence it took."""
        assert player.stdin is not None
        carried = None
        try:
            while True:
                for chunk in self._synthesize(text):
                    if turn != self._turn:
                        break
                    player.stdin.write(chunk)
                player.stdin.flush()
                try:
                    next_turn, text = self._sentences.get_nowait()
                except queue.Empty:
                    break
                if next_turn != turn:
                    carried = (next_turn, text)
                    break
            player.stdin.close()
        except BrokenPipeError:
            log.info("player hushed mid-sentence")
        player.wait()
        with self._lock:
            self._playing = None
        self._on_finished(turn)
        return carried
