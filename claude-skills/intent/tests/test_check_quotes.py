import json
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from check_quotes import Piece, find_transcript, misquoted_pieces, user_messages  # noqa: E402

SAID = [
    "I fidn writing the intent unnatural. I like the solution to come out\nthrough discussion.",
    "Keep Peter's filenames.",
]


@pytest.mark.parametrize(
    ("intent", "misquoted"),
    [
        # A quote passes, however it is wrapped.
        ("I like the solution to come\nout through discussion.", []),
        # A typo corrected in brackets, and a cut.
        ("I [find] writing the intent unnatural. … through discussion.", []),
        # Three dots are a cut too.
        ("I [find] writing the intent unnatural. ... through discussion.", []),
        # A whole sentence the user agreed to, in brackets.
        ("[The agent drafts the intent.]", []),
        # A silent typo fix is a misquote.
        ("I find writing the intent unnatural.", [Piece(1, "I find writing the intent unnatural")]),
        # A silent rewording is a misquote.
        ("I like the answer to come out through discussion.", [Piece(1, "I like the answer to come out through discussion")]),
        # A fragment of a word is not a quote.
        ("[The user] ke the [answer]", [Piece(1, "ke the")]),
        # Two quotes that aren't next to each other in a message are checked apart.
        ("- Keep Peter's filenames.\n- I like the solution to come out", []),
        ("Keep Peter's filenames. I like the solution", [Piece(1, "Keep Peter's filenames. I like the solution")]),
        # A piece can't run from one message into the next.
        ("through discussion. Keep Peter's filenames.", [Piece(1, "through discussion. Keep Peter's filenames")]),
        # Headings, labels, scope markers and the intent's fixed lines are structure.
        (
            "### Title\n\nThis intent is NON-EXHAUSTIVE.\n\nRequirements:\n\n"
            "- (Defer) Keep Peter's filenames.\n\n[] and … indicate claude edits\n",
            [],
        ),
        # Only the format's own labels and the title are structure.
        ("Context:\nDrop Postgres:\n\n# Use MongoDB", [Piece(2, "Drop Postgres"), Piece(4, "# Use MongoDB")]),
        # The line reported is where the misquote is, after a bracket spanning lines.
        ("Requirements:\n\n- [one\n  two] made up", [Piece(4, "made up")]),
    ],
)
def test_misquoted_pieces(intent, misquoted):
    assert misquoted_pieces(intent, SAID) == misquoted


def entry(content, origin):
    return json.dumps({"type": "user", "message": {"role": "user", "content": content}, "origin": {"kind": origin}})


def test_user_messages_keeps_only_what_the_user_typed():
    lines = [
        entry("typed as a string", "human"),
        entry([{"type": "text", "text": "typed as parts"}, {"type": "image"}], "human"),
        entry("typed<system-reminder>injected</system-reminder> with a reminder", "human"),
        entry("a sub-agent's report", "peer"),
        entry("<task-notification>done</task-notification>", "task-notification"),
        entry("<command-name>/rename</command-name>", "plugin"),
        json.dumps({"type": "user", "message": {"content": "[Request interrupted by user]"}}),
        json.dumps({"type": "user", "message": {"content": "This session is being continued"}, "isCompactSummary": True}),
        json.dumps({"type": "assistant", "message": {"content": "the agent's words"}, "origin": {"kind": "human"}}),
    ]
    assert user_messages(lines) == ["typed as a string", "typed as parts", "typed  with a reminder"]


def test_find_transcript_looks_in_every_project(tmp_path):
    transcript = tmp_path / "-home-someone-repo" / "abc.jsonl"
    transcript.parent.mkdir()
    transcript.write_text("")
    assert find_transcript(tmp_path, "abc") == transcript


def test_find_transcript_stops_when_there_is_none(tmp_path):
    with pytest.raises(SystemExit):
        find_transcript(tmp_path, "abc")


def test_find_transcript_falls_back_to_antigravity_brain(tmp_path):
    claude_projects = tmp_path / "claude"
    claude_projects.mkdir()
    gemini = tmp_path / "gemini"
    logs = gemini / "antigravity-cli" / "brain" / "conv-1" / ".system_generated" / "logs"
    logs.mkdir(parents=True)
    compact = logs / "transcript.jsonl"
    compact.write_text("")
    assert find_transcript(claude_projects, "conv-1", gemini) == compact
    full = logs / "transcript_full.jsonl"
    full.write_text("")
    assert find_transcript(claude_projects, "conv-1", gemini) == full


def test_user_messages_reads_antigravity_transcripts():
    lines = [
        json.dumps({
            "type": "USER_INPUT",
            "source": "USER_EXPLICIT",
            "content": "<USER_REQUEST>\nKeep Peter's filenames.\n</USER_REQUEST>\n<ADDITIONAL_METADATA>time</ADDITIONAL_METADATA>",
        }),
        json.dumps({"type": "USER_INPUT", "source": "SYSTEM", "content": "<USER_REQUEST>\nignored\n</USER_REQUEST>"}),
        json.dumps({"type": "PLANNER_RESPONSE", "source": "MODEL", "content": "agent reply"}),
    ]
    assert user_messages(lines) == ["Keep Peter's filenames."]
