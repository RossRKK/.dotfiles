"""What nitpick gets back: pushed, reported for a person, or the resolver broke."""

from dataclasses import dataclass


@dataclass(frozen=True)
class Fixed:
    sha: str
    reply: str | None


@dataclass(frozen=True)
class Reported:
    report: str


@dataclass(frozen=True)
class NoAction:
    reason: str


@dataclass(frozen=True)
class Failed:
    error: str


type Resolution = Fixed | Reported | NoAction | Failed


def to_wire(resolution: Resolution) -> dict[str, str]:
    match resolution:
        case Fixed(sha, reply):
            return {"kind": "fixed", "sha": sha} | ({"reply": reply} if reply else {})
        case Reported(report):
            return {"kind": "reported", "report": report}
        case NoAction(reason):
            return {"kind": "no_action", "reason": reason}
        case Failed(error):
            return {"kind": "failed", "error": error}
