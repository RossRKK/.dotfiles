"""The issue nitpick hands over, parsed once so nothing past here reads raw JSON."""

from dataclasses import dataclass
from typing import Any


class IssueError(ValueError):
    pass


@dataclass(frozen=True)
class PullRequest:
    owner: str
    repo: str
    number: int
    head_ref: str
    head_oid: str
    base_ref: str
    stacked: bool
    dir: str


@dataclass(frozen=True)
class FailingCheck:
    pr: PullRequest
    name: str
    url: str | None


@dataclass(frozen=True)
class Comment:
    author: str
    body: str


@dataclass(frozen=True)
class ReviewThread:
    pr: PullRequest
    thread_id: str
    path: str | None
    line: int | None
    comments: tuple[Comment, ...]


@dataclass(frozen=True)
class TopLevelComment:
    pr: PullRequest
    comment: Comment
    after: tuple[Comment, ...]


@dataclass(frozen=True)
class Conflict:
    pr: PullRequest


@dataclass(frozen=True)
class Restack:
    pr: PullRequest
    base_oid: str
    # The merged PR below's last head, which this PR still carries after GitHub retargeted it.
    old_base_oid: str | None


type Issue = FailingCheck | ReviewThread | TopLevelComment | Conflict | Restack


def parse_issue(raw: Any) -> Issue:
    issue = _object(raw, "issue")
    pr = _pull_request(_object(issue.get("pr"), "pr"))
    match issue.get("kind"):
        case "check":
            return FailingCheck(pr, _string(issue, "name"), _optional(issue, "url", str))
        case "thread":
            return ReviewThread(
                pr,
                _string(issue, "thread_id"),
                _optional(issue, "path", str),
                _optional(issue, "line", int),
                _comments(issue),
            )
        case "comment":
            comment, *after = _comments(issue)
            return TopLevelComment(pr, comment, tuple(after))
        case "conflict":
            return Conflict(pr)
        case "restack":
            return Restack(pr, _string(issue, "base_oid"), _optional(issue, "old_base_oid", str))
        case kind:
            raise IssueError(f"unknown issue kind {kind!r}")


def _pull_request(raw: dict[str, Any]) -> PullRequest:
    number = raw.get("number")
    stacked = raw.get("stacked")
    if not isinstance(number, int) or not isinstance(stacked, bool):
        raise IssueError("pr needs an integer number and a boolean stacked")
    return PullRequest(
        owner=_string(raw, "owner"),
        repo=_string(raw, "repo"),
        number=number,
        head_ref=_string(raw, "head_ref"),
        head_oid=_string(raw, "head_oid"),
        base_ref=_string(raw, "base_ref"),
        stacked=stacked,
        dir=_string(raw, "dir"),
    )


def _comments(issue: dict[str, Any]) -> tuple[Comment, ...]:
    comments = issue.get("comments")
    if not isinstance(comments, list) or not comments:
        raise IssueError(f"a {issue['kind']} issue needs at least one comment")
    return tuple(_comment(_object(raw, "comment")) for raw in comments)


def _comment(raw: dict[str, Any]) -> Comment:
    return Comment(_string(raw, "author"), _string(raw, "body"))


def _object(raw: Any, what: str) -> dict[str, Any]:
    if not isinstance(raw, dict):
        raise IssueError(f"{what} must be an object")
    return raw


def _string(raw: dict[str, Any], key: str) -> str:
    value = raw.get(key)
    if not isinstance(value, str) or not value:
        raise IssueError(f"{key} must be a non-empty string")
    return value


def _optional[T](raw: dict[str, Any], key: str, kind: type[T]) -> T | None:
    value = raw.get(key)
    if value is None:
        return None
    if not isinstance(value, kind) or isinstance(value, bool):
        raise IssueError(f"{key} must be a {kind.__name__}")
    return value
