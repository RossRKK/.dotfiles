#!/usr/bin/env python3
"""Convert Claude Code subagent definitions (*.md) into Antigravity subagent files."""

from __future__ import annotations

import re
import sys
from pathlib import Path

ALL_AGY_TOOLS = (
    "read_file",
    "edit_file",
    "write_file",
    "run_command",
    "manage_task",
    "search_web",
)

CLAUDE_TO_AGY_TOOLS: dict[str, tuple[str, ...]] = {
    "Read": ("read_file",),
    "Glob": ("read_file",),
    "Grep": ("read_file",),
    "Edit": ("edit_file",),
    "MultiEdit": ("edit_file",),
    "NotebookEdit": ("edit_file",),
    "Write": ("write_file",),
    "Bash": ("run_command", "manage_task"),
    "WebSearch": ("search_web",),
    "WebFetch": ("search_web",),
}


def parse_frontmatter(text: str) -> tuple[dict[str, str], str]:
    """Split YAML-like key: value frontmatter from the markdown body."""
    match = re.match(r"\A---\r?\n(.*?)\r?\n---\r?\n?(.*)\Z", text, flags=re.S)
    if not match:
        return {}, text
    meta: dict[str, str] = {}
    for line in match.group(1).splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        key, sep, value = line.partition(":")
        if sep:
            meta[key.strip()] = value.strip()
    return meta, match.group(2)


def split_tool_list(raw: str) -> list[str]:
    stripped = raw.strip()
    if stripped.startswith("[") and stripped.endswith("]"):
        stripped = stripped[1:-1]
    return [item.strip().strip("'\"") for item in stripped.split(",") if item.strip()]


def map_tools(meta: dict[str, str]) -> list[str]:
    """Translate Claude `tools` / `disallowedTools` into an explicit Antigravity tool list."""
    if "tools" in meta:
        granted: list[str] = []
        for tool in split_tool_list(meta["tools"]):
            for agy_tool in CLAUDE_TO_AGY_TOOLS.get(tool, ()):
                if agy_tool not in granted:
                    granted.append(agy_tool)
        return granted or ["read_file"]

    blocked: set[str] = set()
    if "disallowedTools" in meta:
        for tool in split_tool_list(meta["disallowedTools"]):
            blocked.update(CLAUDE_TO_AGY_TOOLS.get(tool, ()))
    return [tool for tool in ALL_AGY_TOOLS if tool not in blocked]


def yaml_quote(value: str) -> str:
    escaped = value.replace("\\", "\\\\").replace('"', '\\"')
    return f'"{escaped}"'


def convert_agent_text(text: str, fallback_name: str) -> tuple[str, str]:
    """Return (agent_name, antigravity_markdown) for a Claude Code agent file."""
    meta, body = parse_frontmatter(text)
    name = meta.get("name") or fallback_name
    description = meta.get("description") or f"Subagent {name}."
    tools = map_tools(meta)

    header = [
        "---",
        f"name: {name}",
        f"description: {yaml_quote(description)}",
        "subagent: true",
        "mainAgent: false",
        "tools:",
        *(f"  - {tool}" for tool in tools),
        "---",
    ]
    clean_body = body.lstrip("\r\n")
    return name, "\n".join(header) + "\n\n" + clean_body


def convert_directory(src_dir: Path, dst_dir: Path) -> list[Path]:
    dst_dir.mkdir(parents=True, exist_ok=True)
    written: list[Path] = []
    for src in sorted(src_dir.glob("*.md")):
        name, converted = convert_agent_text(src.read_text(encoding="utf-8"), src.stem)
        out = dst_dir / f"{name}.md"
        out.write_text(converted, encoding="utf-8")
        written.append(out)
    return written


def main(argv: list[str]) -> int:
    if len(argv) != 3:
        sys.exit(f"usage: {argv[0]} <src_agents_dir> <dst_agents_dir>")
    convert_directory(Path(argv[1]), Path(argv[2]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
