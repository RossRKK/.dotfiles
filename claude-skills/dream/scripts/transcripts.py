"""List, digest and group Claude Code conversations for the dream skill's knowledge base."""

import argparse
import json
import subprocess
import sys
from collections.abc import Iterator
from dataclasses import asdict, dataclass
from pathlib import Path

# Commit trailer marking how far the knowledge base holds a conversation: "<session id> <last timestamp read>".
TRAILER = "Dream-Session"

# Results of these tools are other agents' reports, so they carry the findings.
REPORT_TOOLS = {"Agent", "Task", "SendMessage"}
RESULT_CHARS = 300
REPORT_CHARS = 2000
CALL_CHARS = 200
# Longer human messages are pasted logs or handoffs from tools; their head says what they are.
PASTE_CHARS = 4000

# Sessions started in a temp dir (Linux or macOS) are scripted runs, not Ross's work.
TEMP_ROOTS = ("/tmp/", "/private/tmp/", "/var/folders/")


@dataclass(frozen=True)
class Conversation:
    session_id: str
    path: str
    cwd: str
    title: str | None
    start: str
    end: str
    # Timestamp of the last record the knowledge base already holds.
    dreamed_until: str | None
    # Characters of human and assistant text after dreamed_until.
    new_text_chars: int

    @property
    def slug(self) -> str:
        return f"{self.start[:10]}_{self.end[:10]}_{self.session_id[:8]}"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    listing = commands.add_parser("list", help="conversations with undreamed content")
    listing.add_argument("--projects", type=Path, default=Path.home() / ".claude/projects")
    listing.add_argument("--knowledge-base", type=Path, default=Path.home() / "knowledge-base")
    digest = commands.add_parser("digest", help="one conversation as compact markdown")
    digest.add_argument("transcript", type=Path)
    digest.add_argument("--after", help="only records after this timestamp")
    digest.add_argument("--until", help="only records up to this timestamp")
    group = commands.add_parser("group", help="regroup extracts by knowledge-base area")
    group.add_argument("extracts", type=Path, help="directory of <slug>.md extracts")
    group.add_argument("out", type=Path)
    ledger = commands.add_parser("ledger", help="commit message recording conversations as dreamed")
    ledger.add_argument("pending", type=Path, help="the output of list")
    ledger.add_argument("--subject", required=True)
    args = parser.parse_args()

    match args.command:
        case "list":
            dreamed_by_session = get_dreamed_until(args.knowledge_base)
            for conversation in list_pending(args.projects, dreamed_by_session):
                print(json.dumps(asdict(conversation) | {"slug": conversation.slug}))
        case "digest":
            sys.stdout.writelines(render_digest(read_records(args.transcript), args.after, args.until))
        case "group":
            write_groups(group_extracts(sorted(args.extracts.glob("*.md"))), args.out)
        case "ledger":
            pending = [json.loads(line) for line in args.pending.read_text().splitlines() if line.strip()]
            print(render_ledger(args.subject, pending))


def render_ledger(subject: str, pending: list[dict]) -> str:
    # Git reads trailers from the last paragraph only, so they share one.
    trailers = "\n".join(f"{TRAILER}: {c['session_id']} {c['end']}" for c in pending)
    return f"{subject}\n\n{trailers}\n"


def list_pending(projects: Path, dreamed_by_session: dict[str, str]) -> Iterator[Conversation]:
    # Subagent transcripts sit two levels deeper; their reports reach the parent.
    for path in sorted(projects.glob("*/*.jsonl")):
        try:
            conversation = load_conversation(path, dreamed_by_session)
        except FileNotFoundError:
            continue
        if conversation and conversation.new_text_chars:
            yield conversation


def get_dreamed_until(knowledge_base: Path) -> dict[str, str]:
    log = subprocess.run(
        ["git", "-C", str(knowledge_base), "log", "--all", f"--format=%(trailers:key={TRAILER},valueonly)"],
        capture_output=True,
        text=True,
        check=True,
    ).stdout
    dreamed_by_session: dict[str, str] = {}
    for line in log.splitlines():
        session_id, _, until = line.strip().partition(" ")
        if until and until > dreamed_by_session.get(session_id, ""):
            dreamed_by_session[session_id] = until
    return dreamed_by_session


def load_conversation(path: Path, dreamed_by_session: dict[str, str]) -> Conversation | None:
    records = list(read_records(path))
    users = [r for r in records if r.get("type") == "user"]
    stamps = [r["timestamp"] for r in records if "timestamp" in r]
    # if no one typed in it, or a program drove it, there is nothing of Ross's to learn
    if not users or not stamps or not is_interactive(users[0]):
        return None
    session_id = path.stem
    dreamed_until = dreamed_by_session.get(session_id)
    titles = [r["customTitle"] for r in records if r.get("type") == "custom-title"]
    return Conversation(
        session_id=session_id,
        path=str(path),
        cwd=users[0].get("cwd", ""),
        title=titles[-1] if titles else None,
        start=min(stamps),
        end=max(stamps),
        dreamed_until=dreamed_until,
        new_text_chars=sum(len(text) for text in message_texts(records, dreamed_until)),
    )


def is_interactive(first_user: dict) -> bool:
    entrypoint = first_user.get("entrypoint", "")
    cwd = first_user.get("cwd", "")
    in_temp_dir = f"{cwd.rstrip('/')}/".startswith(TEMP_ROOTS)
    return bool(entrypoint) and not entrypoint.startswith("sdk") and not in_temp_dir


def message_texts(records: list[dict], after: str | None) -> Iterator[str]:
    for record in turns_between(records, after, until=None):
        for block in content_blocks(record):
            if block.get("type") == "text":
                yield block.get("text", "")


def render_digest(records: Iterator[dict], after: str | None, until: str | None) -> Iterator[str]:
    records = list(records)
    tool_names: dict[str, str] = {}
    for record in turns_between(records, after, until):
        speaker = "Ross" if record["type"] == "user" else "Claude"
        for block in content_blocks(record):
            match block.get("type"):
                case "text" if block.get("text", "").strip():
                    text = block["text"].strip()
                    if speaker == "Ross" and len(text) > PASTE_CHARS:
                        text = f"{text[:PASTE_CHARS]}\n…[{len(text) - PASTE_CHARS} more characters pasted]"
                    yield f"\n## {speaker} · {record.get('timestamp', '')}\n\n{text}\n"
                case "tool_use":
                    tool_names[block.get("id", "")] = block.get("name", "")
                    yield f"\n→ {block.get('name')}: {clip(describe_call(block.get('input', {})), CALL_CHARS)}\n"
                case "tool_result":
                    name = tool_names.get(block.get("tool_use_id", ""), "")
                    limit = REPORT_CHARS if name in REPORT_TOOLS else RESULT_CHARS
                    yield f"← {clip(result_text(block.get('content')), limit)}\n"


def turns_between(records: list[dict], after: str | None, until: str | None) -> Iterator[dict]:
    for record in records:
        # Meta records are harness notes; compact summaries restate earlier turns.
        if record.get("type") not in ("user", "assistant") or record.get("isMeta") or record.get("isCompactSummary"):
            continue
        # Slash commands such as /rename and /color are recorded as tagged user text.
        content = record.get("message", {}).get("content")
        if isinstance(content, str) and content.lstrip().startswith(("<command-", "<local-command-")):
            continue
        stamp = record.get("timestamp", "")
        if (after and stamp <= after) or (until and stamp > until):
            continue
        yield record


def content_blocks(record: dict) -> list[dict]:
    content = record.get("message", {}).get("content")
    if isinstance(content, str):
        return [{"type": "text", "text": content}]
    return [block for block in content or [] if isinstance(block, dict)]


def describe_call(tool_input: dict) -> str:
    for key in ("description", "command", "file_path", "prompt", "query", "url"):
        if key in tool_input:
            return str(tool_input[key])
    return json.dumps(tool_input)


def result_text(content: object) -> str:
    if isinstance(content, list):
        return " ".join(part.get("text", "") for part in content if isinstance(part, dict))
    return str(content or "")


def clip(text: str, limit: int) -> str:
    text = " ".join(text.split())
    return text if len(text) <= limit else text[:limit] + "…"


def group_extracts(extracts: list[Path]) -> dict[str, list[str]]:
    """Group extract sections by output file, in the order their conversations ended."""
    groups: dict[str, list[str]] = {}
    for extract in sorted(extracts, key=ended_on):
        for heading, path, body in split_sections(extract.read_text()):
            if not body.strip():
                continue
            name = f"{area_of(path)}.md" if heading == "Knowledge" else "_instructions-and-memory.md"
            title = f"{heading}: {path}" if path else heading
            groups.setdefault(name, []).append(f"## {title} · {extract.stem}\n\n{body.strip()}\n")
    return groups


def ended_on(extract: Path) -> tuple[str, str]:
    """Sort key putting extracts in the order their conversations ended (see Conversation.slug)."""
    _start, end, _session = extract.stem.split("_")
    return end, extract.stem


@dataclass(frozen=True)
class Writer:
    """One writer's share: its grouped input, the directory it owns, and nested directories other writers own."""

    input: str
    owns: str
    leave_alone: list[str]


def plan_writers(group_names: list[str]) -> list[Writer]:
    """A writer per knowledge area; an area enclosing another leaves the inner one to its own writer."""
    dirs = {name: name.removesuffix(".md").replace("__", "/") for name in group_names if not name.startswith("_")}
    return [
        Writer(
            input=name,
            owns=owned,
            leave_alone=sorted(other for other in dirs.values() if other.startswith(f"{owned}/")),
        )
        for name, owned in sorted(dirs.items())
    ]


def split_sections(text: str) -> Iterator[tuple[str, str | None, str]]:
    """Yield (top-level heading, knowledge path or None, body) for an extract."""
    heading, path, lines = None, None, []
    for line in text.splitlines():
        if line.startswith("## ") or (line.startswith("### ") and heading == "Knowledge"):
            if heading:
                yield heading, path, "\n".join(lines)
            if line.startswith("## "):
                # Models decorate headings ("Knowledge:", "Knowledge (none)"); the first word names it.
                heading, path = line[3:].split()[0].strip(":").capitalize(), None
            else:
                path = line[4:].strip().strip("`/")
                for prefix in ("~/knowledge-base/", "knowledge-base/"):
                    path = path.removeprefix(prefix)
            lines = []
        else:
            lines.append(line)
    if heading:
        yield heading, path, "\n".join(lines)


def area_of(path: str | None) -> str:
    """The file stem one writer owns: an ionics project or system, else the path's first two levels."""
    parts = (path or "unsorted").split("/")
    depth = 3 if parts[0] == "ionics" and len(parts) > 2 and parts[1] in ("projects", "systems") else 2
    return "__".join(parts[:depth])


def write_groups(groups: dict[str, list[str]], out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    for name, sections in groups.items():
        (out / name).write_text("\n".join(sections))
    writers = [asdict(writer) for writer in plan_writers(list(groups))]
    (out / "_writers.json").write_text(json.dumps(writers, indent=2) + "\n")


def read_records(path: Path) -> Iterator[dict]:
    with path.open() as handle:
        for line in handle:
            try:
                yield json.loads(line)
            except json.JSONDecodeError:
                # A conversation still being written can end mid-line.
                continue


if __name__ == "__main__":
    main()
