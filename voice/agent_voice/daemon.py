"""Voice mode's decisions: what the editor's commands, the microphone's frames and the
transcriber's results each do. Everything slow runs elsewhere and reports back as an input."""

import enum
import logging
from collections.abc import Callable
from dataclasses import dataclass
from typing import Protocol

from .protocol import (
    Command,
    Hush,
    Listen,
    Speak,
    State,
    Stop,
    Wake,
    error_event,
    partial_event,
    state_event,
    stopped_listening_event,
    utterance_event,
)
from .segmenter import FRAME_SECONDS, Noise, Segmenter, SpeechStarted, Utterance

log = logging.getLogger(__name__)

# How often the words of speech still going on are transcribed again, for the editor to show.
PARTIAL_EVERY_SECONDS = 0.6


class Echo(enum.Enum):
    """How the microphone keeps from hearing the daemon's own voice."""

    # Muted while it speaks: talking over it does nothing.
    MUTED = "muted"
    # The recorder takes the speakers' sound back out (PipeWire's echo-cancel), so talking over it hushes it.
    CANCELLED = "cancelled"


class Purpose(enum.Enum):
    # The words so far, shown while speech goes on.
    PARTIAL = "partial"
    # The whole utterance, which the editor sends.
    FINAL = "final"


@dataclass(frozen=True)
class Transcription:
    session: int
    utterance: int
    purpose: Purpose
    audio: bytes
    vocabulary: str


@dataclass(frozen=True)
class Frame:
    session: int
    audio: bytes


@dataclass(frozen=True)
class Transcribed:
    job: Transcription
    text: str


@dataclass(frozen=True)
class TranscriptionFailed:
    job: Transcription
    message: str


@dataclass(frozen=True)
class MicrophoneEnded:
    """The recorder for `session` stopped on its own, for `reason`."""

    session: int
    reason: str


@dataclass(frozen=True)
class Spoken:
    """The speaker has played, or been hushed in, all it was given for `turn`."""

    turn: int


@dataclass(frozen=True)
class CheckIdle:
    """Time to let the speakers sleep, if they haven't been needed for a while."""


Input = Command | Frame | MicrophoneEnded | Transcribed | TranscriptionFailed | Spoken | CheckIdle

# Starts the microphone for a session, its frames arriving as `Frame` inputs; returns what closes it.
OpenMicrophone = Callable[[int], Callable[[], None]]
# Starts a transcription, its text arriving as a `Transcribed` input.
StartTranscription = Callable[[Transcription], None]
SpeechProbability = Callable[[bytes], float]


class Voice(Protocol):
    def say(self, text: str) -> int:
        """Queue `text` to be said; returns its turn, whose end arrives as a `Spoken` input."""
        ...

    def hush(self) -> None: ...


class KeepAwake(Protocol):
    def keep_awake(self) -> None: ...

    def sleep_if_idle(self) -> None: ...


@dataclass
class _Listening:
    session: int
    vocabulary: str
    close_microphone: Callable[[], None]
    utterance: int = 0
    frames_since_partial: int = 0
    partial_in_flight: bool = False


class Daemon:
    def __init__(
        self,
        speech_probability: SpeechProbability,
        segmenter: Segmenter,
        open_microphone: OpenMicrophone,
        start_transcription: StartTranscription,
        voice: Voice,
        standby: KeepAwake,
        echo: Echo,
        emit: Callable[[str], None],
        partial_every_seconds: float = PARTIAL_EVERY_SECONDS,
    ) -> None:
        self._speech_probability = speech_probability
        self._segmenter = segmenter
        self._open_microphone = open_microphone
        self._start_transcription = start_transcription
        self._voice = voice
        self._standby = standby
        self._echo = echo
        # The turn being said aloud.
        self._speaking: int | None = None
        self._emit = emit
        self._partial_every_frames = max(1, round(partial_every_seconds / FRAME_SECONDS))
        self._sessions = 0
        self._listening: _Listening | None = None

    def handle(self, item: Input) -> None:
        match item:
            case Listen(vocabulary):
                self._listen(vocabulary)
            case Stop():
                self._stop()
            case Speak(text):
                self._standby.keep_awake()
                self._speak(text)
            case Hush():
                self._hush()
                self._emit(state_event(self._state()))
            case Wake():
                self._standby.keep_awake()
            case CheckIdle():
                # Still saying what it was given a while ago: the speakers are in use.
                if self._speaking is not None:
                    self._standby.keep_awake()
                self._standby.sleep_if_idle()
            case Spoken(turn) if turn == self._speaking:
                # Kept awake from the end of what was said, which may be long after it was given.
                self._standby.keep_awake()
                self._speaking = None
                if self._echo == Echo.MUTED:
                    # What the microphone caught was the speakers.
                    self._segmenter.reset()
                self._emit(state_event(self._state()))
            case Frame(session, audio) if self._current(session) and self._hearing_allowed():
                self._frame(audio)
            case MicrophoneEnded(session, reason) if self._current(session):
                self._microphone_ended(reason)
            case Transcribed(job, text) if self._current(job.session):
                self._transcribed(job, text)
            case TranscriptionFailed(job, message) if self._current(job.session):
                self._failed(job, message)

    def _hearing_allowed(self) -> bool:
        return self._speaking is None or self._echo == Echo.CANCELLED

    def _speak(self, text: str) -> None:
        turn = self._voice.say(text)
        if turn != self._speaking:
            self._speaking = turn
            self._emit(state_event(State.SPEAKING))

    def _hush(self) -> None:
        if self._speaking is not None:
            self._voice.hush()
            self._speaking = None
            self._segmenter.reset()

    def _state(self) -> State:
        if self._speaking is not None:
            return State.SPEAKING
        if self._listening is None:
            return State.IDLE
        return State.HEARING if self._segmenter.speaking else State.LISTENING

    def _current(self, session: int) -> bool:
        # Frames and transcripts still in flight from a microphone since closed are dropped.
        return self._listening is not None and self._listening.session == session

    def _listen(self, vocabulary: str) -> None:
        if self._listening is not None:
            self._listening.vocabulary = vocabulary
            return
        self._sessions += 1
        self._segmenter.reset()
        self._listening = _Listening(self._sessions, vocabulary, self._open_microphone(self._sessions))
        log.info("listening, session %d", self._sessions)
        self._emit(state_event(State.LISTENING))

    def _stop(self) -> None:
        if self._listening is not None:
            self._listening.close_microphone()
            log.info("stopped, session %d", self._listening.session)
            self._listening = None
        self._emit(state_event(self._state()))

    def _microphone_ended(self, reason: str) -> None:
        assert self._listening is not None
        log.warning("microphone ended, session %d: %s", self._listening.session, reason)
        self._listening = None
        self._emit(stopped_listening_event(reason))
        self._emit(state_event(self._state()))

    def _frame(self, audio: bytes) -> None:
        listening = self._listening
        assert listening is not None
        match self._segmenter.push(audio, self._speech_probability(audio)):
            case SpeechStarted():
                listening.utterance += 1
                listening.frames_since_partial = 0
                # Talking over it: what it was saying is no longer wanted.
                if self._speaking is not None:
                    self._voice.hush()
                    self._speaking = None
                self._emit(state_event(State.HEARING))
            case Noise():
                self._emit(state_event(State.LISTENING))
            case Utterance(speech):
                log.info("utterance %d of %d bytes", listening.utterance, len(speech))
                self._emit(state_event(State.TRANSCRIBING))
                self._transcribe(listening, Purpose.FINAL, speech)
            case None if self._segmenter.speaking:
                listening.frames_since_partial += 1
                if listening.frames_since_partial >= self._partial_every_frames and not listening.partial_in_flight:
                    # One at a time: on a slow machine partials would otherwise queue ahead of the final.
                    listening.frames_since_partial = 0
                    listening.partial_in_flight = True
                    self._transcribe(listening, Purpose.PARTIAL, self._segmenter.speech_audio())

    def _transcribe(self, listening: _Listening, purpose: Purpose, audio: bytes) -> None:
        self._start_transcription(
            Transcription(listening.session, listening.utterance, purpose, audio, listening.vocabulary)
        )

    def _transcribed(self, job: Transcription, text: str) -> None:
        listening = self._listening
        assert listening is not None
        match job.purpose:
            case Purpose.PARTIAL:
                listening.partial_in_flight = False
                # Words of an utterance already ended would show after its final text.
                if text and job.utterance == listening.utterance and self._segmenter.speaking:
                    self._emit(partial_event(text))
            case Purpose.FINAL:
                if text:
                    self._emit(utterance_event(text))
                self._emit(state_event(self._state()))

    def _failed(self, job: Transcription, message: str) -> None:
        listening = self._listening
        assert listening is not None
        match job.purpose:
            case Purpose.PARTIAL:
                listening.partial_in_flight = False
                log.warning("partial transcription failed: %s", message)
            case Purpose.FINAL:
                self._emit(error_event(f"transcription failed: {message}"))
                self._emit(state_event(self._state()))
