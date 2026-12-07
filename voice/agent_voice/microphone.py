"""Raw 16 kHz 16-bit mono PCM from a recorder process (pw-record, sox) on its stdout."""

import subprocess
import tempfile
import typing
from collections.abc import Iterator
from dataclasses import dataclass

from .segmenter import FRAME_BYTES


@dataclass(frozen=True)
class Microphone:
    _process: subprocess.Popen[bytes]
    _errors: typing.BinaryIO

    @classmethod
    def open(cls, command: list[str]) -> "Microphone":
        # A file, not a pipe, so a chatty recorder can't block on a full stderr.
        errors = tempfile.TemporaryFile()
        # Started here, not on first read, so a close straight after opening still stops it.
        return cls(subprocess.Popen(command, stdout=subprocess.PIPE, stderr=errors), errors)

    def frames(self) -> Iterator[bytes]:
        """Frames until the recorder ends or `close` is called."""
        assert self._process.stdout is not None
        while len(frame := self._process.stdout.read(FRAME_BYTES)) == FRAME_BYTES:
            yield frame

    def why_ended(self) -> str:
        """Why the recorder stopped, once its frames have run out."""
        code = self._process.wait()
        self._errors.seek(0)
        return f"its recorder exited {code}: {self._errors.read().decode(errors='replace').strip()}"

    def close(self) -> None:
        self._process.kill()
        self._process.wait()
