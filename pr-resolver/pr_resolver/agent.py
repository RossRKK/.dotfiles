"""The two agents: one attempts a fix, a fresh one confirms it is trivial. Both are headless Claude runs."""

import json
import subprocess
from dataclasses import dataclass
from importlib.resources import files
from pathlib import Path
from typing import Any, Protocol


@dataclass(frozen=True)
class Attempt:
    trivial: bool
    summary: str
    reply: str
    report: str


@dataclass(frozen=True)
class Verdict:
    trivial: bool
    reason: str


class Agents(Protocol):
    def attempt(self, task: str, tree: Path) -> Attempt: ...

    def confirm(self, task: str, tree: Path) -> Verdict: ...


ATTEMPT_SCHEMA = {
    "type": "object",
    "properties": {
        "trivial": {"type": "boolean"},
        "summary": {"type": "string"},
        "reply": {"type": "string"},
        "report": {"type": "string"},
    },
    "required": ["trivial", "summary", "reply", "report"],
    "additionalProperties": False,
}

VERDICT_SCHEMA = {
    "type": "object",
    "properties": {"trivial": {"type": "boolean"}, "reason": {"type": "string"}},
    "required": ["trivial", "reason"],
    "additionalProperties": False,
}

# The fixer edits and commits; pushing is left to the resolver, which leases the head it saw.
FIXER_TOOLS = ["Read", "Edit", "Write", "Glob", "Grep", "Bash"]
FIXER_DENIED = ["Bash(git push:*)", "Bash(gh pr:*)", "Bash(gh api:*)"]
CONFIRMER_TOOLS = ["Read", "Glob", "Grep", "Bash(git diff:*)", "Bash(git log:*)", "Bash(git show:*)"]


class ClaudeAgents:
    def attempt(self, task: str, tree: Path) -> Attempt:
        answer = _claude(_prompt("attempt.md", task), tree, ATTEMPT_SCHEMA, FIXER_TOOLS, FIXER_DENIED)
        return Attempt(bool(answer["trivial"]), str(answer["summary"]), str(answer["reply"]), str(answer["report"]))

    def confirm(self, task: str, tree: Path) -> Verdict:
        answer = _claude(_prompt("confirm.md", task), tree, VERDICT_SCHEMA, CONFIRMER_TOOLS, [])
        return Verdict(bool(answer["trivial"]), str(answer["reason"]))


def _prompt(name: str, task: str) -> str:
    return files("pr_resolver").joinpath("prompts", name).read_text() + "\n\n" + task


def _claude(prompt: str, tree: Path, schema: dict[str, Any], tools: list[str], denied: list[str]) -> dict[str, Any]:
    command = [
        "claude",
        "-p",
        prompt,
        "--output-format",
        "stream-json",
        "--verbose",
        "--json-schema",
        json.dumps(schema),
        "--permission-mode",
        "acceptEdits",
        "--allowedTools",
        *tools,
    ]
    if denied:
        command += ["--disallowedTools", *denied]
    done = subprocess.run(command, cwd=tree, capture_output=True, text=True, check=False)
    answer = structured_answer(done.stdout.splitlines())
    if answer is None:
        raise RuntimeError(f"claude gave no structured answer (exit {done.returncode}): {done.stderr.strip()[-500:]}")
    return answer


def structured_answer(lines: list[str]) -> dict[str, Any] | None:
    """The run's answer: the result carrying structured output, as a mod's own commands can add later results."""
    for line in lines:
        try:
            message = json.loads(line)
        except json.JSONDecodeError:
            continue
        if message.get("type") == "result" and isinstance(message.get("structured_output"), dict):
            return message["structured_output"]
    return None
