"""Voice mode's decisions: what the editor's commands, the microphone's frames and the
transcriber's results each do. Everything slow runs elsewhere and reports back as an input."""

import logging
from collections.abc import Callable
from dataclasses import dataclass

from .protocol import Command, Listen, State, Stop, error_event, state_event, utterance_event
from .segmenter import Noise, Segmenter, SpeechStarted, Utterance

log = logging.getLogger(__name__)


@dataclass(frozen=True)
class Frame:
    session: int
    audio: bytes


@dataclass(frozen=True)
class Transcribed:
    session: int
    text: str


@dataclass(frozen=True)
class TranscriptionFailed:
    session: int
    message: str


Input = Command | Frame | Transcribed | TranscriptionFailed

# Starts the microphone for a session, its frames arriving as `Frame` inputs; returns what closes it.
OpenMicrophone = Callable[[int], Callable[[], None]]
# Transcribes audio for a session with a vocabulary, the text arriving as a `Transcribed` input.
StartTranscription = Callable[[int, bytes, str], None]
SpeechProbability = Callable[[bytes], float]


@dataclass
class _Listening:
    session: int
    vocabulary: str
    close_microphone: Callable[[], None]


class Daemon:
    def __init__(
        self,
        speech_probability: SpeechProbability,
        segmenter: Segmenter,
        open_microphone: OpenMicrophone,
        start_transcription: StartTranscription,
        emit: Callable[[str], None],
    ) -> None:
        self._speech_probability = speech_probability
        self._segmenter = segmenter
        self._open_microphone = open_microphone
        self._start_transcription = start_transcription
        self._emit = emit
        self._sessions = 0
        self._listening: _Listening | None = None

    def handle(self, item: Input) -> None:
        match item:
            case Listen(vocabulary):
                self._listen(vocabulary)
            case Stop():
                self._stop()
            case Frame(session, audio) if self._current(session):
                self._frame(audio)
            case Transcribed(session, text) if self._current(session):
                self._transcribed(text)
            case TranscriptionFailed(session, message) if self._current(session):
                self._emit(error_event(f"transcription failed: {message}"))
                self._emit(state_event(State.LISTENING))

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
        self._emit(state_event(State.IDLE))

    def _frame(self, audio: bytes) -> None:
        assert self._listening is not None
        match self._segmenter.push(audio, self._speech_probability(audio)):
            case SpeechStarted():
                self._emit(state_event(State.HEARING))
            case Noise():
                self._emit(state_event(State.LISTENING))
            case Utterance(speech):
                log.info("utterance of %d bytes", len(speech))
                self._emit(state_event(State.TRANSCRIBING))
                self._start_transcription(self._listening.session, speech, self._listening.vocabulary)

    def _transcribed(self, text: str) -> None:
        if text:
            self._emit(utterance_event(text))
        self._emit(state_event(State.HEARING if self._segmenter.speaking else State.LISTENING))
