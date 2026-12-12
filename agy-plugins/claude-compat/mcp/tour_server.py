#!/usr/bin/env python3
"""Minimal stdio MCP server exposing fishmonger.tour `show` and `end` tools to Antigravity."""

from __future__ import annotations

import json
import os
import subprocess
import sys
import time
from pathlib import Path

HOOKS_DIR = Path(__file__).resolve().parent.parent / "hooks"
if str(HOOKS_DIR) not in sys.path:
    sys.path.insert(0, str(HOOKS_DIR))

from agent_status import find_process_chain, runtime_dir  # noqa: E402
from tour_progress import tour_dir  # noqa: E402

SHOW_DESCRIPTION = (
    "Lead the user through several places in the code, in order: a walkthrough of a change, or everywhere something happens. "
    "Each step is a file, an optional 1-based line and a markdown note on what to see there. The first step opens at once, or "
    "waits for the user if they are editing, and the user steps through the rest; each prompt then says which step they are on. "
    "A new tour replaces the current one. For a single place, open it with nvim-open instead."
)

END_DESCRIPTION = "End the current tour once its walkthrough is done, closing its list."

SHOW_SCHEMA = {
    "type": "object",
    "properties": {
        "title": {"type": "string", "description": "What the tour is of"},
        "steps": {
            "type": "array",
            "minItems": 1,
            "items": {
                "type": "object",
                "properties": {
                    "file": {"type": "string", "description": "Relative to the working directory, or absolute"},
                    "line": {"type": "integer", "minimum": 1},
                    "description": {"type": "string", "description": "Markdown: what to see here"},
                },
                "required": ["file", "description"],
            },
        },
    },
    "required": ["title", "steps"],
}

TOOLS = [
    {"name": "show", "description": SHOW_DESCRIPTION, "inputSchema": SHOW_SCHEMA},
    {"name": "end", "description": END_DESCRIPTION, "inputSchema": {"type": "object", "properties": {}}},
]


def active_session_context(status_dir: Path | None = None, agent_pid: int | None = None) -> tuple[str, str]:
    """Resolve (session_id, cwd) from the calling agy process's active-session marker."""
    pid = agent_pid if agent_pid is not None else find_process_chain()[0]
    marker = (status_dir or runtime_dir()) / f"agy-active-session.{pid}.json"
    if marker.is_file():
        try:
            data = json.loads(marker.read_text(encoding="utf-8"))
            if isinstance(data, dict) and isinstance(data.get("session"), str) and data["session"]:
                return data["session"], str(data.get("cwd") or os.getcwd())
        except (OSError, json.JSONDecodeError):
            pass
    return f"agy-{pid}", os.getcwd()


def parse_show_args(args: object) -> tuple[str, list[dict]] | str:
    if not isinstance(args, dict):
        return "A tour needs a title."
    title = args.get("title")
    steps = args.get("steps")
    if not isinstance(title, str) or not title:
        return "A tour needs a title."
    if not isinstance(steps, list) or not steps:
        return "A tour needs at least one step."
    for idx, step in enumerate(steps, start=1):
        if not isinstance(step, dict):
            return f"Step {idx} needs a file, a description and, if any, a line of 1 or more."
        file_arg = step.get("file")
        desc = step.get("description")
        line = step.get("line")
        line_ok = line is None or (isinstance(line, int) and not isinstance(line, bool) and line >= 1)
        if not isinstance(file_arg, str) or not isinstance(desc, str) or not line_ok:
            return f"Step {idx} needs a file, a description and, if any, a line of 1 or more."
    return title, steps


def resolve_steps(steps: list[dict], cwd: str) -> list[dict] | str:
    resolved: list[dict] = []
    missing: list[str] = []
    for step in steps:
        raw_path = step["file"]
        full_path = raw_path if os.path.isabs(raw_path) else os.path.join(cwd, raw_path)
        entry: dict = {"path": full_path, "description": step["description"]}
        if step.get("line") is not None:
            entry["line"] = step["line"]
        resolved.append(entry)
        if not Path(full_path).is_file() and full_path not in missing:
            missing.append(full_path)
    if missing:
        return f"No such file: {', '.join(missing)}"
    return resolved


def call_nvim(server: str, fn: str, argument: dict) -> str | None:
    payload = json.dumps(argument).replace("'", "''")
    expr = f"luaeval('require(\"fishmonger.tour\").{fn}(_A) or \"\"', json_decode('{payload}'))"
    try:
        res = subprocess.run(
            ["nvim", "--server", server, "--remote-expr", expr],
            capture_output=True,
            text=True,
            timeout=5,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        return str(exc)
    if res.returncode != 0:
        return res.stderr.strip() or f"nvim exited {res.returncode}"
    return res.stdout.strip() or None


def handle_show(
    args: object,
    *,
    server: str | None = None,
    session_ctx: tuple[str, str] | None = None,
    state_home: Path | None = None,
    nvim_caller=call_nvim,
) -> tuple[bool, str]:
    parsed = parse_show_args(args)
    if isinstance(parsed, str):
        return True, parsed
    title, raw_steps = parsed

    session_id, cwd = session_ctx if session_ctx is not None else active_session_context()
    steps = resolve_steps(raw_steps, cwd)
    if isinstance(steps, str):
        return True, steps

    nvim_server = os.environ.get("NVIM") if server is None else server
    if not nvim_server:
        return True, "No NVIM server in environment; cannot open a tour in nvim."

    directory = tour_dir(state_home)
    directory.mkdir(parents=True, exist_ok=True)
    report_path = directory / f"{session_id}.json"
    meta_path = directory / f"{session_id}.meta.json"
    tour_id = f"agy-tour-{int(time.time() * 1000)}"

    refusal = nvim_caller(
        nvim_server,
        "show",
        {
            "id": tour_id,
            "title": title,
            "steps": steps,
            "session": session_id,
            "report": str(report_path),
        },
    )
    if refusal:
        return True, f"nvim could not show the tour: {refusal}"

    meta_path.write_text(
        json.dumps(
            {
                "kind": "shown",
                "id": tour_id,
                "title": title,
                "stepCount": len(steps),
                "report": str(report_path),
            }
        ),
        encoding="utf-8",
    )
    return False, f'Showing tour "{title}", {len(steps)} steps; step 1 is open.'


def handle_end(
    *,
    server: str | None = None,
    session_ctx: tuple[str, str] | None = None,
    state_home: Path | None = None,
    nvim_caller=call_nvim,
) -> tuple[bool, str]:
    session_id, _ = session_ctx if session_ctx is not None else active_session_context()
    directory = tour_dir(state_home)
    meta_path = directory / f"{session_id}.meta.json"
    report_path = directory / f"{session_id}.json"

    if not meta_path.is_file():
        return False, "No tour was showing."

    try:
        meta = json.loads(meta_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        meta = {}
    title = meta.get("title") or ""
    meta_path.unlink(missing_ok=True)
    report_path.unlink(missing_ok=True)

    nvim_server = os.environ.get("NVIM") if server is None else server
    if nvim_server:
        nvim_caller(nvim_server, "finish", {"session": session_id})
    return False, f'Ended tour "{title}".'


def handle_rpc(request: dict) -> dict | None:
    method = request.get("method")
    req_id = request.get("id")
    params = request.get("params") or {}

    if method == "initialize":
        return {
            "jsonrpc": "2.0",
            "id": req_id,
            "result": {
                "protocolVersion": params.get("protocolVersion") or "2024-11-05",
                "capabilities": {"tools": {}},
                "serverInfo": {"name": "tour", "version": "1.0.0"},
            },
        }
    if method == "notifications/initialized":
        return None
    if method == "ping":
        return {"jsonrpc": "2.0", "id": req_id, "result": {}}
    if method == "tools/list":
        return {"jsonrpc": "2.0", "id": req_id, "result": {"tools": TOOLS}}
    if method == "tools/call":
        name = params.get("name")
        arguments = params.get("arguments") or {}
        if name == "show":
            is_err, text = handle_show(arguments)
        elif name == "end":
            is_err, text = handle_end()
        else:
            is_err, text = True, f"Unknown tool: {name}"
        return {
            "jsonrpc": "2.0",
            "id": req_id,
            "result": {"content": [{"type": "text", "text": text}], "isError": is_err},
        }
    if req_id is None:
        return None
    return {
        "jsonrpc": "2.0",
        "id": req_id,
        "error": {"code": -32601, "message": f"Method not found: {method}"},
    }


def main() -> int:
    for raw in sys.stdin:
        line = raw.strip()
        if not line:
            continue
        try:
            req = json.loads(line)
        except json.JSONDecodeError:
            continue
        resp = handle_rpc(req)
        if resp is not None:
            sys.stdout.write(json.dumps(resp) + "\n")
            sys.stdout.flush()
    return 0


if __name__ == "__main__":
    sys.exit(main())
