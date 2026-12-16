"""Pocket TTS's audio as the speaker's 16-bit PCM."""

from collections.abc import Iterable, Iterator

import numpy as np
import numpy.typing as npt


def pcm16(chunks: Iterable[npt.NDArray[np.floating]]) -> Iterator[bytes]:
    """Each chunk of samples in [-1, 1] as little-endian 16-bit PCM, anything louder clipped."""
    for chunk in chunks:
        yield (np.clip(chunk, -1.0, 1.0) * 32767).astype("<i2").tobytes()
