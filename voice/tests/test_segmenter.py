from agent_voice.segmenter import FRAME_BYTES, Noise, Segmenter, Settings, SpeechStarted, Utterance

SETTINGS = Settings(threshold=0.5, end_silence_seconds=0.096, min_speech_seconds=0.064, pre_roll_seconds=0.064)
# At 32 ms a frame: 3 silent frames end speech, 2 voiced frames are words, 2 frames of pre-roll.


def frame(label: int) -> bytes:
    return bytes([label]) * FRAME_BYTES


def feed(segmenter: Segmenter, probabilities: list[float]) -> list:
    return [segmenter.push(frame(i), p) for i, p in enumerate(probabilities)]


def test_silence_completes_nothing():
    assert feed(Segmenter(SETTINGS), [0.1] * 10) == [None] * 10


def test_speech_then_a_long_enough_pause_is_an_utterance_with_its_pre_roll_and_without_the_pause():
    events = feed(Segmenter(SETTINGS), [0.1, 0.1, 0.1, 0.9, 0.9, 0.2, 0.9, 0.1, 0.1, 0.1])
    assert events[3] == SpeechStarted()
    assert events[:3] == [None] * 3 and events[4:9] == [None] * 5
    # Frames 1-2 are pre-roll; the gap at 5 is shorter than a pause so stays; 7-9 are the pause.
    assert events[9] == Utterance(b"".join(frame(i) for i in range(1, 7)))


def test_speech_too_short_to_be_words_is_noise():
    events = feed(Segmenter(SETTINGS), [0.9, 0.1, 0.1, 0.1])
    assert events == [SpeechStarted(), None, None, Noise()]


def test_after_an_utterance_it_listens_for_the_next():
    segmenter = Segmenter(SETTINGS)
    feed(segmenter, [0.9, 0.9, 0.1, 0.1, 0.1])
    assert not segmenter.speaking
    assert segmenter.push(frame(9), 0.9) == SpeechStarted()
    assert segmenter.speaking


def test_reset_drops_speech_in_progress():
    segmenter = Segmenter(SETTINGS)
    feed(segmenter, [0.9, 0.9])
    segmenter.reset()
    assert not segmenter.speaking
    assert feed(segmenter, [0.1, 0.1, 0.1]) == [None] * 3
