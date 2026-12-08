"""Check that an INTENT file says only what the user said.

Every piece of the intent outside `[brackets]` and `…` must appear word for
word in the user's messages of a Claude Code session. Prints each piece that
doesn't, with its line, and exits 1 if there are any.

Usage: check_quotes.py <intent.md> <session id>
"""

import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path

# Lines of the intent format that are structure, not the user's words.
NON_EXHAUSTIVE = "This intent is NON-EXHAUSTIVE."
EDIT_KEY = "[] and … indicate claude edits"
SCOPE_MARKERS = ("(Defer for now)", "(Defer)", "(Accept for now)")


@dataclass(frozen=True)
class Piece:
    line: int
    text: str


def main(argv: list[str]) -> int:
    intent_path, session_id = argv[1], argv[2]
    transcript = find_transcript(Path.home() / ".claude" / "projects", session_id)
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
    return [piece for piece in unbracketed_pieces(intent) if piece.text not in corpus]


def user_messages(transcript_lines: list[str]) -> list[str]:
    """The text the user typed, from the lines of a session's JSONL transcript."""
    messages = []
    for line in transcript_lines:
        entry = json.loads(line)
        if entry.get("type") != "user" or entry.get("isMeta"):
            continue
        text = message_text(entry["message"]["content"])
        if is_typed_by_user(text):
            messages.append(re.sub(r"<system-reminder>.*?</system-reminder>", " ", text, flags=re.S))
    return messages


def unbracketed_pieces(intent: str) -> list[Piece]:
    """Each stretch of the intent between edits, list items and paragraphs."""
    pieces = []
    for first_line, block in blocks(intent):
        # A bracket keeps its newlines, so the line numbers after it stay right.
        marked = re.sub(r"\[[^\]]*\]", lambda m: "\0" + "\n" * m.group().count("\n"), block)
        for run in re.finditer(r"[^\0…]+", marked):
            text = normalise(run.group()).strip(" .,;:")
            if re.search(r"\w", text):
                words_start = run.start() + len(run.group()) - len(run.group().lstrip())
                pieces.append(Piece(first_line + marked.count("\n", 0, words_start), text))
    return pieces


def blocks(intent: str) -> list[tuple[int, str]]:
    """Paragraphs and list items, each with its first line; structure lines dropped."""
    found: list[tuple[int, list[str]]] = []
    in_block = False
    for number, line in enumerate(intent.splitlines(), start=1):
        line = drop_scope_markers(line)
        if is_structure(line):
            in_block = False
            continue
        item = re.match(r"\s*[-*] (.*)", line)
        if item or not in_block:
            found.append((number, []))
            in_block = True
        found[-1][1].append(item.group(1) if item else line)
    return [(number, "\n".join(lines)) for number, lines in found]


def is_structure(line: str) -> bool:
    stripped = line.strip()
    return (
        not stripped
        or stripped.startswith("#")
        or stripped in (NON_EXHAUSTIVE, EDIT_KEY)
        or re.fullmatch(r"[A-Z][A-Za-z ]*:", stripped) is not None
    )


def drop_scope_markers(line: str) -> str:
    for marker in SCOPE_MARKERS:
        line = line.replace(marker, " ")
    return line


def message_text(content: str | list[dict]) -> str:
    if isinstance(content, str):
        return content
    return "\n".join(part["text"] for part in content if part.get("type") == "text")


def is_typed_by_user(text: str) -> bool:
    return bool(text.strip()) and not re.match(
        r"\s*(<command-|<local-command|\[Request interrupted)", text
    )


def normalise(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


if __name__ == "__main__":
    sys.exit(main(sys.argv))
