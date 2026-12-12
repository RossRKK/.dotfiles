#!/usr/bin/env python3
"""PreInvocation hook: report the user's progress in an active fishmonger.tour."""

from __future__ import annotations

import json
import os
import sys
from pathlib import Path


def tour_dir(state_home: Path | None = None) -> Path:
    base = state_home or Path(os.environ.get("XDG_STATE_HOME") or (Path.home() / ".local" / "state"))
    return base / "claude-tour"


def format_ranges(indices: list[int]) -> str:
    runs: list[list[int]] = []
    for index in sorted(indices):
        if runs and index == runs[-1][1] + 1:
            runs[-1][1] = index
        else:
            runs.append([index, index])
    return ", ".join(f"{start}" if start == end else f"{start}-{end}" for start, end in runs)


def parse_report(text: str) -> dict | None:
    try:
        value = json.loads(text)
    except json.JSONDecodeError:
        return None
    if not isinstance(value, dict):
        return None
    if not isinstance(value.get("id"), str):
        return None
    if value.get("status") not in ("active", "dismissed"):
        return None
    current = value.get("current")
    if current is not None and not isinstance(current, int):
        return None
    visited = value.get("visited")
    if not isinstance(visited, list) or not all(isinstance(n, int) for n in visited):
        return None
    return value


def check_progress(session_id: str, state_home: Path | None = None) -> str | None:
    if not session_id:
        return None
    directory = tour_dir(state_home)
    meta_path = directory / f"{session_id}.meta.json"
    if not meta_path.is_file():
        return None
    try:
        meta = json.loads(meta_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None
    if not isinstance(meta, dict):
        return None

    kind = meta.get("kind")
    if kind == "dismissed":
        title = meta.get("title") or ""
        meta_path.unlink(missing_ok=True)
        return f'The user dismissed tour "{title}".'

    if kind != "shown":
        return None

    tour_id = meta.get("id")
    title = meta.get("title") or ""
    step_count = int(meta.get("stepCount") or 0)
    report_path = Path(meta.get("report") or (directory / f"{session_id}.json"))
    if not report_path.is_file():
        return None
    report = parse_report(report_path.read_text(encoding="utf-8", errors="replace"))
    if report is None or report["id"] != tour_id:
        return None

    if report["status"] == "dismissed":
        meta_path.unlink(missing_ok=True)
        report_path.unlink(missing_ok=True)
        return f'The user dismissed tour "{title}".'

    current = report.get("current")
    if current is None:
        return f'tour "{title}": no step opened yet, {step_count} steps.'
    visited = format_ranges(report["visited"]) if report["visited"] else "none visited yet"
    return f'tour "{title}": on step {current} of {step_count}, visited {visited}.' if report["visited"] else f'tour "{title}": on step {current} of {step_count}, {visited}.'


def main() -> int:
    raw = sys.stdin.read().strip()
    try:
        payload = json.loads(raw) if raw else {}
    except json.JSONDecodeError:
        payload = {}
    session_id = payload.get("conversationId") or payload.get("session_id") or ""
    try:
        line = check_progress(str(session_id))
    except Exception:
        line = None
    out = {"injectSteps": [{"systemMessage": {"systemMessage": line}}]} if line else {}
    sys.stdout.write(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
