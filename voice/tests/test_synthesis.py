import numpy as np

from agent_voice.synthesis import pcm16


def test_samples_become_little_endian_16_bit_pcm_chunk_by_chunk():
    chunks = [np.array([0.0, 1.0], dtype=np.float32), np.array([-1.0], dtype=np.float32)]
    assert list(pcm16(chunks)) == [b"\x00\x00\xff\x7f", b"\x01\x80"]


def test_samples_louder_than_full_scale_are_clipped():
    assert list(pcm16([np.array([1.5, -2.0], dtype=np.float32)])) == [b"\xff\x7f\x01\x80"]
