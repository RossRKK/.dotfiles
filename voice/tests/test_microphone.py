import sys

from agent_voice.microphone import Microphone
from agent_voice.segmenter import FRAME_BYTES


def test_frames_are_whole_frames_of_the_recorders_output():
    recorder = [
        sys.executable,
        "-c",
        f"import sys; sys.stdout.buffer.write(bytes(range(256)) * {FRAME_BYTES * 2 // 256 + 1})",
    ]
    microphone = Microphone.open(recorder)
    frames = list(microphone.frames())
    microphone.close()
    assert [len(frame) for frame in frames] == [FRAME_BYTES, FRAME_BYTES]


def test_close_stops_a_recorder_that_never_ends():
    microphone = Microphone.open([sys.executable, "-c", "import time; time.sleep(60)"])
    microphone.close()
    assert list(microphone.frames()) == []
