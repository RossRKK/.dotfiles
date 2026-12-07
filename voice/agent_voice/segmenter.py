"""Splits microphone frames into utterances by their voice-activity probability."""

from dataclasses import dataclass, field

SAMPLE_RATE = 16_000
FRAME_SAMPLES = 512  # Silero VAD's fixed window at 16 kHz
FRAME_BYTES = FRAME_SAMPLES * 2  # 16-bit mono PCM
FRAME_SECONDS = FRAME_SAMPLES / SAMPLE_RATE


@dataclass(frozen=True)
class Settings:
    threshold: float = 0.5
    # A pause this long ends the utterance, which voice mode then sends.
    end_silence_seconds: float = 1.5
    # Speech shorter than this is a cough or a click, not words.
    min_speech_seconds: float = 0.25
    # Audio kept from before speech is detected, so its first syllable isn't clipped.
    pre_roll_seconds: float = 0.3

    def frames(self, seconds: float) -> int:
        return max(1, round(seconds / FRAME_SECONDS))


@dataclass(frozen=True)
class SpeechStarted:
    pass


@dataclass(frozen=True)
class Utterance:
    audio: bytes


@dataclass(frozen=True)
class Noise:
    """Speech that ended before it was long enough to be words."""


Event = SpeechStarted | Utterance | Noise


@dataclass
class _Speech:
    frames: list[bytes]
    speech_frames: int = 0
    trailing_silence: int = 0


@dataclass
class Segmenter:
    settings: Settings = field(default_factory=Settings)
    _pre_roll: list[bytes] = field(default_factory=list)
    _speech: _Speech | None = None

    def push(self, frame: bytes, probability: float) -> Event | None:
        """Take the next frame and its speech probability; say what, if anything, it completed."""
        voiced = probability >= self.settings.threshold
        if self._speech is None:
            return self._idle(frame, voiced)
        return self._speaking(self._speech, frame, voiced)

    @property
    def speaking(self) -> bool:
        return self._speech is not None

    def speech_audio(self) -> bytes:
        """The speech going on so far, with its pre-roll; empty when there is none."""
        return b"".join(self._speech.frames) if self._speech is not None else b""

    def reset(self) -> None:
        self._pre_roll.clear()
        self._speech = None

    def _idle(self, frame: bytes, voiced: bool) -> Event | None:
        if not voiced:
            self._pre_roll = (self._pre_roll + [frame])[-self.settings.frames(self.settings.pre_roll_seconds) :]
            return None
        self._speech = _Speech(frames=self._pre_roll + [frame], speech_frames=1)
        self._pre_roll = []
        return SpeechStarted()

    def _speaking(self, speech: _Speech, frame: bytes, voiced: bool) -> Event | None:
        speech.frames.append(frame)
        if voiced:
            speech.speech_frames += 1
            speech.trailing_silence = 0
            return None
        speech.trailing_silence += 1
        if speech.trailing_silence < self.settings.frames(self.settings.end_silence_seconds):
            return None
        self._speech = None
        if speech.speech_frames < self.settings.frames(self.settings.min_speech_seconds):
            return Noise()
        return Utterance(b"".join(speech.frames[: len(speech.frames) - speech.trailing_silence]))
