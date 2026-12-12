#!/usr/bin/env python3
"""PreInvocation hook: tell Antigravity when triage.nvim's review of this repo changes."""

from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

MAX_FILES = 50
NVIM_TIMEOUT_S = 2.0

GROUPS: tuple[tuple[str, str], ...] = (
    ("rejected", "rejected"),
    ("revised", "rejected, then edited (to re-review)"),
    ("stale", "approved, then edited (to re-review)"),
    ("changed", "not reviewed yet"),
    ("approved", "approved"),
)
STATUSES = frozenset(status for status, _ in GROUPS)


def state_file(session_id: str, state_dir: Path | None = None) -> Path:
    base = state_dir or (Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp") / "agy-triage-state")
    base.mkdir(parents=True, exist_ok=True)
    return base / f"{session_id}.json"


def parse_review(value: object) -> dict | None | str:
    if value is None:
        return None
    if not isinstance(value, dict):
        return "unknown"
    root = value.get("root")
    base = value.get("base")
    label = value.get("label")
    files = value.get("files")
    if not isinstance(root, str) or not isinstance(base, str):
        return "unknown"
    if label is not None and not isinstance(label, str):
        return "unknown"
    if not isinstance(files, list):
        return "unknown"
    for item in files:
        if not isinstance(item, dict):
            return "unknown"
        if not isinstance(item.get("rel"), str) or item.get("status") not in STATUSES:
            return "unknown"
    return value


def describe(review: dict) -> str:
    label = review.get("label")
    against = f"{review['base']} ({label})" if label else review["base"]
    files = review["files"]
    if not files:
        return f"triage: reviewing this repo against {against}; no files changed."
    groups = []
    for status, group_label in GROUPS:
        matching = [f["rel"] for f in files if f["status"] == status]
        if matching:
            groups.append((group_label, matching))
    counts = ", ".join(f"{len(items)} {group_label}" for group_label, items in groups)
    lines = [f"triage: reviewing this repo against {against}, {len(files)} files: {counts}."]
    room = MAX_FILES
    for group_label, items in groups:
        shown = items[:room]
        room -= len(shown)
        if shown:
            lines.append(f"{group_label}: {', '.join(shown)}")
    hidden = len(files) - MAX_FILES
    if hidden > 0:
        lines.append(f"… and {hidden} more")
    return "\n".join(lines)


def query_nvim(server: str, cwd: str) -> dict | None | str:
    payload = json.dumps(cwd).replace("'", "''")
    lua = "package.loaded.triage and package.loaded.triage.review(_A) or nil"
    expr = f"json_encode(luaeval('{lua}', json_decode('{payload}')))"
    try:
        res = subprocess.run(
            ["nvim", "--server", server, "--remote-expr", expr],
            capture_output=True,
            text=True,
            timeout=NVIM_TIMEOUT_S,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return "unknown"
    if res.returncode != 0:
        return "unknown"
    try:
        return parse_review(json.loads(res.stdout))
    except json.JSONDecodeError:
        return "unknown"


def check_news(
    session_id: str,
    cwd: str,
    server: str | None = None,
    state_dir: Path | None = None,
    fetcher=query_nvim,
) -> str | None:
    nvim_server = os.environ.get("NVIM") if server is None else server
    if not nvim_server or not session_id or not cwd:
        return None
    review = fetcher(nvim_server, cwd)
    if review == "unknown":
        return None

    now = json.dumps(review, sort_keys=True) if review is not None else None
    path = state_file(session_id, state_dir)
    before: str | None = None
    if path.is_file():
        try:
            saved = json.loads(path.read_text(encoding="utf-8"))
            if isinstance(saved, dict):
                before = saved.get("told")
        except (OSError, json.JSONDecodeError):
            before = None

    if now == before:
        return None

    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps({"told": now}), encoding="utf-8")
    os.replace(tmp, path)

    if review is not None:
        return describe(review)
    return "triage: review mode is now off in this repo; the review last reported no longer stands."


def main() -> int:
    raw = sys.stdin.read().strip()
    try:
        payload = json.loads(raw) if raw else {}
    except json.JSONDecodeError:
        payload = {}
    session_id = payload.get("conversationId") or payload.get("session_id") or ""
    cwd = payload.get("cwd") or ""
    try:
        line = check_news(str(session_id), str(cwd))
    except Exception:
        line = None
    out = {"injectSteps": [{"systemMessage": {"systemMessage": line}}]} if line else {}
    sys.stdout.write(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
