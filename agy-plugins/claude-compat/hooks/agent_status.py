#!/usr/bin/env python3
"""Antigravity lifecycle hook: publish session status, name, and colour for fishmonger and agent_chat."""

from __future__ import annotations

import fcntl
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

PALETTE = ("red", "blue", "green", "yellow", "purple", "cyan", "pink", "orange")
FALLBACK_ADJECTIVES = (
    "amber", "brisk", "calm", "clear", "crisp", "dusk", "fern", "frost",
    "gentle", "gold", "keen", "kind", "lively", "misty", "moss", "nimble",
    "quiet", "rapid", "sage", "silver", "steady", "sunny", "swift", "warm",
)
FALLBACK_NOUNS = (
    "badger", "birch", "brook", "cedar", "crane", "finch", "fox", "grove",
    "hawk", "heron", "larch", "lynx", "maple", "otter", "owl", "pine",
    "plover", "raven", "robin", "seal", "sparrow", "swift", "tern", "wren",
)
AGENT_COMMS = {"agy", ".agy-wrapped", ".agy-unwrapped", "antigravity"}


def runtime_dir() -> Path:
    base = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
    path = Path(base) / "claude-agents"
    path.mkdir(parents=True, exist_ok=True)
    return path


def write_atomically(path: Path, data: dict) -> None:
    tmp = path.with_name(f"{path.name}.{os.getpid()}.tmp")
    tmp.write_text(json.dumps(data, separators=(",", ":")), encoding="utf-8")
    os.replace(tmp, path)


def _proc_parent_and_comm_linux(pid: int) -> tuple[int, str] | None:
    try:
        comm = Path(f"/proc/{pid}/comm").read_text(encoding="utf-8").strip()
        stat = Path(f"/proc/{pid}/stat").read_text(encoding="utf-8")
    except OSError:
        return None
    after = stat.rsplit(") ", 1)
    if len(after) != 2:
        return None
    fields = after[1].split()
    if len(fields) < 2:
        return None
    try:
        ppid = int(fields[1])
    except ValueError:
        return None
    return ppid, comm


def _proc_parent_and_comm_ps(pid: int) -> tuple[int, str] | None:
    try:
        res = subprocess.run(
            ["ps", "-o", "ppid=,comm=", "-p", str(pid)],
            capture_output=True,
            text=True,
            timeout=2,
            check=False,
        )
    except OSError:
        return None
    line = res.stdout.strip()
    if not line:
        return None
    parts = line.split(None, 1)
    if len(parts) != 2:
        return None
    try:
        ppid = int(parts[0])
    except ValueError:
        return None
    return ppid, os.path.basename(parts[1].strip())


def find_process_chain(start_pid: int | None = None) -> tuple[int, list[int]]:
    """Return (agent_pid, ancestor_pids) walking up from start_pid."""
    use_proc = Path("/proc").is_dir()
    pid = os.getppid() if start_pid is None else start_pid
    pids: list[int] = []
    agent_pid: int | None = None
    seen: set[int] = set()
    while pid > 1 and pid not in seen:
        seen.add(pid)
        pids.append(pid)
        info = _proc_parent_and_comm_linux(pid) if use_proc else _proc_parent_and_comm_ps(pid)
        if info is None:
            break
        ppid, comm = info
        if agent_pid is None and comm in AGENT_COMMS:
            agent_pid = pid
        if ppid <= 1 or ppid == pid:
            break
        pid = ppid
    return (agent_pid if agent_pid is not None else (pids[0] if pids else os.getppid())), pids


def pid_alive(pid: int) -> bool:
    if pid <= 1:
        return False
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True


def linux_start_time(pid: int) -> str | None:
    try:
        stat = Path(f"/proc/{pid}/stat").read_text(encoding="utf-8")
    except OSError:
        return None
    after = stat.rsplit(") ", 1)
    if len(after) != 2:
        return None
    fields = after[1].split()
    return fields[19] if len(fields) > 19 else None


def role_name(cwd: str) -> str | None:
    if os.environ.get("WORKSPACE_TERMINAL") != "1" or not cwd:
        return None
    config_home = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    roles_file = config_home / "claude-roles"
    if not roles_file.is_file():
        return None
    here = os.path.realpath(cwd)
    for line in roles_file.read_text(encoding="utf-8", errors="replace").splitlines():
        parts = line.strip().split(None, 1)
        if len(parts) != 2:
            continue
        checkout, role = parts
        expanded = os.path.expanduser(checkout)
        if os.path.realpath(expanded) == here and role.strip():
            return role.strip()
    return None


def session_name(session_id: str, cwd: str) -> str:
    role = role_name(cwd)
    if role:
        return role
    env_name = os.environ.get("CLAUDE_AGENT_NAME", "").strip()
    if env_name:
        return env_name
    digest = hashlib.sha256(session_id.encode("utf-8")).hexdigest()
    seed = int(digest[:15], 16)
    petname = shutil.which("petname")
    if petname:
        try:
            res = subprocess.run(
                [petname, "--lists", "small", "--seed", str(seed), "--words", "2"],
                capture_output=True,
                text=True,
                timeout=3,
                check=False,
            )
            if res.returncode == 0 and res.stdout.strip():
                return res.stdout.strip()
        except OSError:
            pass
    adj = FALLBACK_ADJECTIVES[seed % len(FALLBACK_ADJECTIVES)]
    noun = FALLBACK_NOUNS[(seed // len(FALLBACK_ADJECTIVES)) % len(FALLBACK_NOUNS)]
    return f"{adj}-{noun}"


def live_colours(status_dir: Path, exclude_session: str) -> list[str]:
    colours: list[str] = []
    use_proc = Path("/proc").is_dir()

    for path in status_dir.glob("*.colour"):
        try:
            pid = int(path.stem)
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError, json.JSONDecodeError):
            continue
        if use_proc:
            if str(data.get("pid_start")) != str(linux_start_time(pid)):
                continue
        elif not pid_alive(pid):
            continue
        colour = data.get("colour")
        if isinstance(colour, str) and colour in PALETTE:
            colours.append(colour)

    for path in status_dir.glob("*.json"):
        if path.name.startswith("agy-active-session.") or path.stem == exclude_session:
            continue
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            continue
        agent_pid = data.get("agent_pid")
        colour = data.get("colour")
        if isinstance(agent_pid, int) and pid_alive(agent_pid) and isinstance(colour, str) and colour in PALETTE:
            colours.append(colour)

    return colours


def pick_colour(status_dir: Path, session_id: str) -> str:
    lock_path = status_dir / "colours.lock"
    with lock_path.open("a+", encoding="utf-8") as lock_file:
        fcntl.flock(lock_file.fileno(), fcntl.LOCK_EX)
        try:
            live = live_colours(status_dir, session_id)
            counts = {c: 0 for c in PALETTE}
            for colour in live:
                counts[colour] = counts.get(colour, 0) + 1
            return min(PALETTE, key=lambda c: (counts[c], PALETTE.index(c)))
        finally:
            fcntl.flock(lock_file.fileno(), fcntl.LOCK_UN)


def tool_activity(payload: dict) -> str:
    call = payload.get("toolCall")
    if not isinstance(call, dict):
        return ""
    name = str(call.get("name") or "")
    args = call.get("args") if isinstance(call.get("args"), dict) else {}
    for key in ("toolSummary", "Description", "description", "Path", "file_path", "CommandLine", "command", "query", "Prompt", "prompt"):
        val = args.get(key)
        if isinstance(val, str) and val.strip():
            first_line = val.strip().splitlines()[0][:100]
            return f"{name}: {first_line}" if name else first_line
    return name


def last_assistant_text(transcript_path: str) -> str:
    if not transcript_path:
        return ""
    path = Path(transcript_path)
    if not path.is_file():
        return ""
    try:
        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()[-80:]
    except OSError:
        return ""
    for line in reversed(lines):
        try:
            entry = json.loads(line)
        except json.JSONDecodeError:
            continue
        if entry.get("type") == "PLANNER_RESPONSE":
            content = entry.get("content")
            if isinstance(content, str) and content.strip():
                return content
    return ""


def first_non_blank_line(text: str, limit: int = 120) -> str:
    for line in text.splitlines():
        stripped = line.strip()
        if stripped:
            return stripped[:limit]
    return ""


def handle_event(event: str, payload: dict, status_dir: Path | None = None, process_chain: tuple[int, list[int]] | None = None) -> dict | None:
    session = payload.get("conversationId") or payload.get("session_id")
    if not isinstance(session, str) or not session:
        return None

    target_dir = status_dir or runtime_dir()
    target_dir.mkdir(parents=True, exist_ok=True)
    record_path = target_dir / f"{session}.json"

    existing: dict = {}
    if record_path.is_file():
        try:
            existing = json.loads(record_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            existing = {}

    cwd = payload.get("cwd") or existing.get("cwd") or ""
    transcript = payload.get("transcriptPath") or existing.get("transcript") or ""
    agent_pid, pids = process_chain if process_chain is not None else find_process_chain()

    name = existing.get("name") or session_name(session, cwd)
    colour = existing.get("colour") or pick_colour(target_dir, session)

    state = event
    detail = ""
    summary = ""

    if event == "start":
        state = "new"
    elif event == "busy":
        state = "busy"
        last_input = payload.get("lastUserInput") or ""
        detail = first_non_blank_line(str(last_input), 120)
    elif event == "ran":
        state = "busy"
        detail = tool_activity(payload)
    elif event == "tool":
        call = payload.get("toolCall") if isinstance(payload.get("toolCall"), dict) else {}
        tool_name = str(call.get("name") or "")
        if tool_name == "ask_question":
            state = "asking"
            questions = (call.get("args") or {}).get("questions") if isinstance(call.get("args"), dict) else None
            if isinstance(questions, list) and questions and isinstance(questions[0], dict):
                detail = str(questions[0].get("question") or "")[:120]
        else:
            if existing.get("state") in ("permission", "asking", "plan"):
                return None
            state = "busy"
            detail = tool_activity(payload)
    elif event == "stop":
        text = last_assistant_text(transcript)
        tail = text[-400:]
        state = "asked" if re.search(r'\?["\'*_`)]*\s*$', tail) else "done"
        detail = re.sub(r"\s+", " ", tail).strip()[-120:]
        first = first_non_blank_line(text, 160)
        summary = re.sub(r"^[#>*_\s-]+", "", first)[:160]

    record = {
        "session": session,
        "chat_session": session,
        "name": name,
        "colour": colour,
        "state": state,
        "detail": detail,
        "summary": summary,
        "cwd": cwd,
        "transcript": transcript,
        "agent_pid": agent_pid,
        "pids": pids,
    }
    write_atomically(record_path, record)

    # Record active session for the parent agy process so sibling MCP servers (tour) can resolve conversationId + cwd.
    if event in ("start", "busy", "tool"):
        write_atomically(
            target_dir / f"agy-active-session.{agent_pid}.json",
            {"session": session, "cwd": cwd},
        )

    return record


def main(argv: list[str]) -> int:
    event = argv[1] if len(argv) > 1 else "busy"
    raw = sys.stdin.read().strip()
    try:
        payload = json.loads(raw) if raw else {}
    except json.JSONDecodeError:
        payload = {}
    try:
        handle_event(event, payload)
    except Exception:
        pass
    sys.stdout.write('{"decision": "allow"}' if event == "tool" else "{}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
