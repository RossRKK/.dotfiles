import pytest

from pr_resolver.issue import (
    Comment,
    Conflict,
    FailingCheck,
    IssueError,
    PullRequest,
    Restack,
    ReviewThread,
    TopLevelComment,
    parse_issue,
)

PR = {
    "owner": "me",
    "repo": "thing",
    "number": 7,
    "head_ref": "feature",
    "head_oid": "abc",
    "base_ref": "main",
    "stacked": False,
    "dir": "/repo",
}
PARSED = PullRequest("me", "thing", 7, "feature", "abc", "main", False, "/repo")


@pytest.mark.parametrize(
    ("raw", "issue"),
    [
        ({"kind": "check", "pr": PR, "id": "check:lint", "name": "lint"}, FailingCheck(PARSED, "lint", None)),
        (
            {"kind": "check", "pr": PR, "id": "check:lint", "name": "lint", "url": "https://ci"},
            FailingCheck(PARSED, "lint", "https://ci"),
        ),
        (
            {
                "kind": "thread",
                "pr": PR,
                "id": "thread:T1",
                "thread_id": "T1",
                "path": "a.py",
                "line": 3,
                "comments": [{"author": "rev", "body": "typo"}],
            },
            ReviewThread(PARSED, "T1", "a.py", 3, (Comment("rev", "typo"),)),
        ),
        (
            {
                "kind": "comment",
                "pr": PR,
                "id": "comment:42:T1",
                "comment_id": 42,
                "subject_id": "PR_7",
                "comments": [{"author": "claude", "body": "- [ ] stale doc"}, {"author": "pat", "body": "+1"}],
            },
            TopLevelComment(PARSED, Comment("claude", "- [ ] stale doc"), (Comment("pat", "+1"),)),
        ),
        ({"kind": "conflict", "pr": PR, "id": "conflict"}, Conflict(PARSED)),
        ({"kind": "restack", "pr": PR, "id": "restack", "base_oid": "def"}, Restack(PARSED, "def", None)),
        (
            {"kind": "restack", "pr": PR, "id": "restack", "base_oid": "def", "old_base_oid": "fed"},
            Restack(PARSED, "def", "fed"),
        ),
    ],
)
def test_each_kind_of_issue_parses(raw, issue):
    assert parse_issue(raw) == issue


@pytest.mark.parametrize(
    "raw",
    [
        [],
        {"kind": "dance", "pr": PR},
        {"kind": "check", "pr": PR},
        {"kind": "check", "pr": {**PR, "number": "7"}, "name": "lint"},
        {"kind": "check", "pr": {**PR, "stacked": "no"}, "name": "lint"},
        {"kind": "check", "pr": {**PR, "head_oid": ""}, "name": "lint"},
        {"kind": "thread", "pr": PR, "id": "thread:T1", "thread_id": "T1", "comments": []},
        {"kind": "thread", "pr": PR, "id": "thread:T1", "comments": [{"author": "a", "body": "b"}]},
        {
            "kind": "thread",
            "pr": PR,
            "id": "thread:T1",
            "thread_id": "T1",
            "line": True,
            "comments": [{"author": "a", "body": "b"}],
        },
        {"kind": "restack", "pr": PR},
        {"kind": "comment", "pr": PR, "id": "comment:42:T1", "comments": []},
        {"kind": "comment", "pr": PR, "id": "comment:42:T1", "comments": ["typo"]},
    ],
)
def test_anything_else_is_refused(raw):
    with pytest.raises(IssueError):
        parse_issue(raw)
