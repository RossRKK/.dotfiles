"""Check that an INTENT file's text outside [brackets] and … is word for word what the user typed in a session."""

import json
import os
import re
import sys
from dataclasses import dataclass
from pathlib import Path

# Fixed text of the intent format, not the user's words.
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
    gemini_dir = Path(os.environ.get("GEMINI_CONFIG_DIR") or Path.home() / ".gemini")
    transcript = find_transcript(config_dir / "projects", session_id, gemini_dir)
    said = user_messages(transcript.read_text().splitlines())
    misquoted = misquoted_pieces(Path(intent_path).read_text(), said)
    for piece in misquoted:
        print(f"{intent_path}:{piece.line}: not said: {piece.text}")
    return 1 if misquoted else 0


def find_transcript(projects_dir: Path, session_id: str, gemini_dir: Path | None = None) -> Path:
    matches = list(projects_dir.glob(f"*/{session_id}.jsonl"))
    if len(matches) == 1:
        return matches[0]
    if len(matches) > 1:
        sys.exit(f"expected one transcript for session {session_id}, found {len(matches)}")
    if gemini_dir is not None:
        for product in ("antigravity-cli", "antigravity", "antigravity-ide"):
            logs_dir = gemini_dir / product / "brain" / session_id / ".system_generated" / "logs"
            for name in ("transcript_full.jsonl", "transcript.jsonl"):
                candidate = logs_dir / name
                if candidate.is_file():
                    return candidate
    sys.exit(f"expected one transcript for session {session_id}, found 0")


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
        # Antigravity transcript entries wrap explicit user turns in <USER_REQUEST>.
        if entry.get("type") == "USER_INPUT" and entry.get("source") == "USER_EXPLICIT":
            content = entry.get("content", "")
            if isinstance(content, str):
                match = re.search(r"<USER_REQUEST>\s*(.*?)\s*</USER_REQUEST>", content, flags=re.S)
                messages.append(match.group(1) if match else content)
            continue
        # Sub-agent reports, task notifications and commands are user entries too.
        if entry.get("type") != "user" or entry.get("origin", {}).get("kind") != "human":
            continue
        text = message_text(entry["message"]["content"])
        # The harness injects reminders into the user's messages.
        messages.append(re.sub(r"<system-reminder>.*?</system-reminder>", " ", text, flags=re.S))
    return messages


def quoted_pieces(intent: str) -> list[Piece]:
    pieces = []
    for first_line, block in paragraphs_and_items(intent):
        # A bracket keeps its newlines, so the line numbers after it stay right.
        marked = re.sub(r"\[[^\]]*\]", lambda m: "\0" + "\n" * m.group().count("\n"), block)
        for run in re.finditer(r"[^\0…]+", marked.replace("...", "…")):
            # A quote cut mid-sentence may end in punctuation the user didn't type there.
            text = normalise(run.group()).strip(" .,;:")
            if re.search(r"\w", text):
                first_word_offset = run.start() + len(run.group()) - len(run.group().lstrip())
                pieces.append(Piece(first_line + marked.count("\n", 0, first_word_offset), text))
    return pieces


def paragraphs_and_items(intent: str) -> list[tuple[int, str]]:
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
