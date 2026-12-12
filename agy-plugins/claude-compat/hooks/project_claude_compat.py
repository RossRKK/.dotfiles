#!/usr/bin/env python3
"""SessionStart hook: load a repository's Claude Code instructions, skills, commands, and agents."""

from __future__ import annotations

import json
import os
import re
import sys
from pathlib import Path

MAX_RULE_BYTES = 24_000


def parse_frontmatter(text: str) -> tuple[dict[str, str], str]:
    match = re.match(r"\A---\r?\n(.*?)\r?\n---\r?\n?(.*)\Z", text, flags=re.S)
    if not match:
        return {}, text
    meta: dict[str, str] = {}
    current_key: str | None = None
    for line in match.group(1).splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if current_key and (line.startswith(" ") or line.startswith("\t")):
            part = line.strip()
            meta[current_key] = f"{meta[current_key]} {part}".strip()
            continue
        key, sep, value = line.partition(":")
        if sep:
            k = key.strip()
            v = value.strip()
            if v in (">", ">-", "|", "|-"):
                v = ""
            meta[k] = v.strip("'\"")
            current_key = k
        else:
            current_key = None
    return meta, match.group(2)


def first_summary_line(body: str) -> str:
    for line in body.splitlines():
        cleaned = line.strip().lstrip("#").strip()
        if cleaned:
            return cleaned[:160]
    return ""


def ancestor_dirs(start: Path) -> list[Path]:
    """Return directories from repo root down to `start` (inclusive)."""
    try:
        current = start.resolve()
    except OSError:
        return []
    if not current.is_dir():
        return []

    home = Path.home().resolve()
    chain: list[Path] = []
    while True:
        chain.append(current)
        if (current / ".git").exists():
            break
        parent = current.parent
        if parent == current or current == home:
            break
        current = parent
    chain.reverse()
    return chain


def collect_roots(payload: dict) -> list[Path]:
    candidates: list[Path] = []
    cwd = payload.get("cwd")
    if isinstance(cwd, str) and cwd:
        candidates.append(Path(cwd))
    for ws in payload.get("workspacePaths") or []:
        if isinstance(ws, str) and ws:
            candidates.append(Path(ws))

    dirs: list[Path] = []
    seen: set[str] = set()
    for base in candidates:
        for directory in ancestor_dirs(base):
            key = os.path.realpath(directory)
            if key not in seen:
                seen.add(key)
                dirs.append(directory)
    return dirs


def native_rule_realpaths(directory: Path) -> set[str]:
    paths: set[str] = set()
    for name in ("AGENTS.md", "GEMINI.md"):
        candidate = directory / name
        if candidate.is_file():
            paths.add(os.path.realpath(candidate))
    return paths


def native_skill_realpaths(directory: Path) -> set[str]:
    paths: set[str] = set()
    for dotdir in (".agents", ".agent", "_agents", "_agent"):
        skills_dir = directory / dotdir / "skills"
        if skills_dir.is_dir():
            for skill_md in skills_dir.glob("*/SKILL.md"):
                if skill_md.is_file():
                    paths.add(os.path.realpath(skill_md))
    return paths


def read_capped(path: Path) -> str:
    raw = path.read_bytes()
    if len(raw) <= MAX_RULE_BYTES:
        return raw.decode("utf-8", errors="replace").strip()
    cut = raw[:MAX_RULE_BYTES].decode("utf-8", errors="replace")
    cut = cut.rsplit("\n", 1)[0]
    return f"{cut}\n\n[Truncated at {MAX_RULE_BYTES} bytes; read {path} for the rest.]"


def build_system_message(payload: dict) -> str | None:
    dirs = collect_roots(payload)
    if not dirs:
        return None

    home_claude = os.path.realpath(Path.home() / ".claude" / "CLAUDE.md")
    seen_rules: set[str] = {home_claude}
    seen_skills: set[str] = set()
    seen_commands: set[str] = set()
    seen_agents: set[str] = set()

    rules: list[tuple[Path, str]] = []
    skills: list[tuple[str, Path, str]] = []
    commands: list[tuple[str, Path, str]] = []
    agents: list[tuple[str, Path, str]] = []

    for directory in dirs:
        seen_rules.update(native_rule_realpaths(directory))
        seen_skills.update(native_skill_realpaths(directory))

        for rel in ("CLAUDE.md", ".claude/CLAUDE.md", "CLAUDE.local.md"):
            candidate = directory / rel
            if not candidate.is_file():
                continue
            real = os.path.realpath(candidate)
            if real in seen_rules:
                continue
            seen_rules.add(real)
            content = read_capped(candidate)
            if content:
                rules.append((candidate, content))

        skills_dir = directory / ".claude" / "skills"
        if skills_dir.is_dir():
            for skill_md in sorted(skills_dir.glob("*/SKILL.md")):
                if not skill_md.is_file():
                    continue
                real = os.path.realpath(skill_md)
                if real in seen_skills:
                    continue
                seen_skills.add(real)
                meta, body = parse_frontmatter(skill_md.read_text(encoding="utf-8", errors="replace"))
                name = meta.get("name") or skill_md.parent.name
                desc = meta.get("description") or first_summary_line(body)
                skills.append((name, skill_md, desc))

        commands_dir = directory / ".claude" / "commands"
        if commands_dir.is_dir():
            for cmd_md in sorted(commands_dir.rglob("*.md")):
                if not cmd_md.is_file():
                    continue
                real = os.path.realpath(cmd_md)
                if real in seen_commands:
                    continue
                seen_commands.add(real)
                rel_parts = cmd_md.relative_to(commands_dir).with_suffix("").parts
                cmd_name = ":".join(rel_parts)
                meta, body = parse_frontmatter(cmd_md.read_text(encoding="utf-8", errors="replace"))
                desc = meta.get("description") or first_summary_line(body)
                commands.append((cmd_name, cmd_md, desc))

        agents_dir = directory / ".claude" / "agents"
        if agents_dir.is_dir():
            for agent_md in sorted(agents_dir.glob("*.md")):
                if not agent_md.is_file():
                    continue
                real = os.path.realpath(agent_md)
                if real in seen_agents:
                    continue
                seen_agents.add(real)
                meta, body = parse_frontmatter(agent_md.read_text(encoding="utf-8", errors="replace"))
                name = meta.get("name") or agent_md.stem
                desc = meta.get("description") or first_summary_line(body)
                agents.append((name, agent_md, desc))

    sections: list[str] = []
    if rules:
        rule_blocks = [f"### Project Claude instructions ({path})\n\n{text}" for path, text in rules]
        sections.append("\n\n".join(rule_blocks))

    if skills:
        lines = [
            "### Project Claude skills",
            "Read a skill's SKILL.md before following it when relevant to the user's request:",
            *(f"- {name} ({path}): {desc}" if desc else f"- {name} ({path})" for name, path, desc in skills),
        ]
        sections.append("\n".join(lines))

    if commands:
        lines = [
            "### Project Claude slash commands",
            "When the user invokes one of these commands (e.g. /<name>), read its file and follow its instructions:",
            *(f"- /{name} ({path}): {desc}" if desc else f"- /{name} ({path})" for name, path, desc in commands),
        ]
        sections.append("\n".join(lines))

    if agents:
        lines = [
            "### Project Claude subagents",
            "Project-specific subagent definitions (read the file and use define_subagent if needed):",
            *(f"- {name} ({path}): {desc}" if desc else f"- {name} ({path})" for name, path, desc in agents),
        ]
        sections.append("\n".join(lines))

    return "\n\n".join(sections) if sections else None


def main() -> int:
    raw = sys.stdin.read().strip()
    try:
        payload = json.loads(raw) if raw else {}
    except json.JSONDecodeError:
        payload = {}
    message = build_system_message(payload)
    if message:
        out = {"injectSteps": [{"systemMessage": {"systemMessage": message}}]}
    else:
        out = {}
    sys.stdout.write(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
