"""Check that an INTENT file says only what the user said.

Every piece of the intent outside `[brackets]` and `…` must appear word for
word in the user's messages of a Claude Code session. Prints each piece that
doesn't, with its line, and exits 1 if there are any.

Usage: check_quotes.py <intent.md> <session id>
"""

import json
import os
import re
import sys
from dataclasses import dataclass
from pathlib import Path

# Lines of the intent format that are structure, not the user's words.
NON_EXHAUSTIVE = "This intent is NON-EXHAUSTIVE."
EDIT_KEY = "[] and … indicate claude edits"
SCOPE_MARKERS = ("(Defer for now)", "(Defer)", "(Accept for now)")
SECTION_LABELS = ("Goal:", "Context:", "Requirements:", "Testing:")


@dataclass(frozen=True)
class Piece:
    line: int
    text: str


def main(argv: list[str]) -> int:
    intent_path, session_id = argv[1], argv[2]
    config_dir = Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude")
    transcript = find_transcript(config_dir / "projects", session_id)
    said = user_messages(transcript.read_text().splitlines())
    misquoted = misquoted_pieces(Path(intent_path).read_text(), said)
    for piece in misquoted:
        print(f"{intent_path}:{piece.line}: not said: {piece.text}")
    return 1 if misquoted else 0


def find_transcript(projects_dir: Path, session_id: str) -> Path:
    matches = list(projects_dir.glob(f"*/{session_id}.jsonl"))
    if len(matches) != 1:
        sys.exit(f"expected one transcript for session {session_id}, found {len(matches)}")
    return matches[0]


def misquoted_pieces(intent: str, said: list[str]) -> list[Piece]:
    # A separator no message contains, so a piece can't match across two.
    corpus = "\0".join(normalise(message) for message in said)
    return [piece for piece in quoted_pieces(intent) if not said_whole(piece.text, corpus)]


def said_whole(text: str, corpus: str) -> bool:
    """Whether text is in corpus starting and ending on word boundaries, so a word's fragment isn't a quote."""
    return re.search(rf"(?<!\w){re.escape(text)}(?!\w)", corpus) is not None


def user_messages(transcript_lines: list[str]) -> list[str]:
    messages = []
    for line in transcript_lines:
        entry = json.loads(line)
        # Sub-agent reports, task notifications and commands are user entries too.
        if entry.get("type") != "user" or entry.get("origin", {}).get("kind") != "human":
            continue
        text = message_text(entry["message"]["content"])
        # The harness injects reminders into the user's messages.
        messages.append(re.sub(r"<system-reminder>.*?</system-reminder>", " ", text, flags=re.S))
    return messages


def quoted_pieces(intent: str) -> list[Piece]:
    """Each stretch of the intent between edits, list items and paragraphs."""
    pieces = []
    for first_line, block in paragraphs_and_items(intent):
        # A bracket keeps its newlines, so the line numbers after it stay right.
        marked = re.sub(r"\[[^\]]*\]", lambda m: "\0" + "\n" * m.group().count("\n"), block)
        for run in re.finditer(r"[^\0…]+", marked.replace("...", "…")):
            text = normalise(run.group()).strip(" .,;:")
            if re.search(r"\w", text):
                first_word_offset = run.start() + len(run.group()) - len(run.group().lstrip())
                pieces.append(Piece(first_line + marked.count("\n", 0, first_word_offset), text))
    return pieces


def paragraphs_and_items(intent: str) -> list[tuple[int, str]]:
    """Paragraphs and list items, each with its first line; structure lines dropped."""
    found: list[tuple[int, list[str]]] = []
    in_block = False
    for number, line in enumerate(intent.splitlines(), start=1):
        line = drop_scope_markers(line)
        if is_structure(number, line):
            in_block = False
            continue
        item = re.match(r"\s*[-*] (.*)", line)
        if item or not in_block:
            found.append((number, []))
            in_block = True
        found[-1][1].append(item.group(1) if item else line)
    return [(number, "\n".join(lines)) for number, lines in found]


def is_structure(number: int, line: str) -> bool:
    stripped = line.strip()
    is_title = number == 1 and stripped.startswith("### ")
    return is_title or stripped in ("", NON_EXHAUSTIVE, EDIT_KEY, *SECTION_LABELS)


def drop_scope_markers(line: str) -> str:
    for marker in SCOPE_MARKERS:
        line = line.replace(marker, " ")
    return line


def message_text(content: str | list[dict]) -> str:
    if isinstance(content, str):
        return content
    return "\n".join(part["text"] for part in content if part.get("type") == "text")


def normalise(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


if __name__ == "__main__":
    sys.exit(main(sys.argv))
