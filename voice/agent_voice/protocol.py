"""The daemon's line-delimited JSON protocol with its editor: commands in, events out."""

import enum
import json
from dataclasses import dataclass


@dataclass(frozen=True)
class Listen:
    """Open the microphone; `vocabulary` is spelling context for the transcriber."""

    vocabulary: str


@dataclass(frozen=True)
class Stop:
    """Close the microphone, dropping any speech not yet transcribed."""


@dataclass(frozen=True)
class Speak:
    """Say `text` aloud after anything already being said."""

    text: str


@dataclass(frozen=True)
class Hush:
    """Stop saying anything, dropping what is waiting to be said."""


@dataclass(frozen=True)
class Wake:
    """Something may soon be said: wake the speakers, and keep them awake for a while."""


Command = Listen | Stop | Speak | Hush | Wake


class ProtocolError(ValueError):
    pass


def parse_command(line: str) -> Command:
    try:
        message = json.loads(line)
    except json.JSONDecodeError as error:
        raise ProtocolError(f"not JSON: {error}") from error
    match message:
        case {"type": "listen", "vocabulary": str(vocabulary)}:
            return Listen(vocabulary)
        case {"type": "stop"}:
            return Stop()
        case {"type": "speak", "text": str(text)}:
            return Speak(text)
        case {"type": "hush"}:
            return Hush()
        case {"type": "wake"}:
            return Wake()
    raise ProtocolError(f"unknown command: {line.strip()}")


class State(enum.Enum):
    LOADING = "loading"
    IDLE = "idle"
    LISTENING = "listening"
    HEARING = "hearing"
    TRANSCRIBING = "transcribing"
    SPEAKING = "speaking"


def state_event(state: State) -> str:
    return json.dumps({"type": "state", "state": state.value})


def partial_event(text: str) -> str:
    """The words of speech still going on, as heard so far."""
    return json.dumps({"type": "partial", "text": text})


def utterance_event(text: str) -> str:
    return json.dumps({"type": "utterance", "text": text})


def error_event(message: str) -> str:
    return json.dumps({"type": "error", "message": message})


def stopped_listening_event(reason: str) -> str:
    """The microphone went without being asked to stop: the editor is no longer heard."""
    return json.dumps({"type": "stopped_listening", "reason": reason})
