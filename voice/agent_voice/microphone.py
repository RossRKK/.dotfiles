"""Raw 16 kHz 16-bit mono PCM from a recorder process (pw-record, sox) on its stdout."""

import subprocess
from collections.abc import Iterator
from dataclasses import dataclass

from .segmenter import FRAME_BYTES


@dataclass(frozen=True)
class Microphone:
    _process: subprocess.Popen[bytes]

    @classmethod
    def open(cls, command: list[str]) -> "Microphone":
        # Started here, not on first read, so a close straight after opening still stops it.
        return cls(subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL))

    def frames(self) -> Iterator[bytes]:
        """Frames until the recorder ends or `close` is called."""
        assert self._process.stdout is not None
        while len(frame := self._process.stdout.read(FRAME_BYTES)) == FRAME_BYTES:
            yield frame

    def close(self) -> None:
        self._process.kill()
        self._process.wait()
