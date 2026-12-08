"""The two agents: one attempts the issue, a fresh one confirms what it decided. Both are headless Claude runs."""

import json
import subprocess
from dataclasses import dataclass
from enum import StrEnum
from importlib.resources import files
from pathlib import Path
from typing import Any, Protocol


class Outcome(StrEnum):
    FIXED = "fixed"
    NO_ACTION = "no_action"
    NEEDS_PERSON = "needs_person"


@dataclass(frozen=True)
class Attempt:
    outcome: Outcome
    summary: str
    reply: str
    # Why nothing needs doing, for no_action; what the next person needs, for needs_person.
    report: str


@dataclass(frozen=True)
class Verdict:
    agrees: bool
    reason: str


class Agents(Protocol):
    def attempt(self, task: str, tree: Path) -> Attempt: ...

    def confirm_fix(self, task: str, tree: Path) -> Verdict: ...

    def confirm_no_action(self, task: str, tree: Path) -> Verdict: ...


ATTEMPT_SCHEMA = {
    "type": "object",
    "properties": {
        "outcome": {"type": "string", "enum": [o.value for o in Outcome]},
        "summary": {"type": "string"},
        "reply": {"type": "string"},
        "report": {"type": "string"},
    },
    "required": ["outcome", "summary", "reply", "report"],
    "additionalProperties": False,
}

VERDICT_SCHEMA = {
    "type": "object",
    "properties": {"agrees": {"type": "boolean"}, "reason": {"type": "string"}},
    "required": ["agrees", "reason"],
    "additionalProperties": False,
}

# The fixer edits and commits; pushing is left to the resolver, which leases the head it saw.
FIXER_TOOLS = ["Read", "Edit", "Write", "Glob", "Grep", "Bash"]
FIXER_DENIED = ["Bash(git push:*)", "Bash(gh pr:*)", "Bash(gh api:*)"]
CONFIRMER_TOOLS = [
    "Read",
    "Glob",
    "Grep",
    "Bash(git diff:*)",
    "Bash(git log:*)",
    "Bash(git show:*)",
    "Bash(gh run view:*)",
]


class ClaudeAgents:
    def attempt(self, task: str, tree: Path) -> Attempt:
        answer = _claude(_prompt("attempt.md", task), tree, ATTEMPT_SCHEMA, FIXER_TOOLS, FIXER_DENIED)
        return Attempt(Outcome(answer["outcome"]), str(answer["summary"]), str(answer["reply"]), str(answer["report"]))

    def confirm_fix(self, task: str, tree: Path) -> Verdict:
        return _verdict(_claude(_prompt("confirm_fix.md", task), tree, VERDICT_SCHEMA, CONFIRMER_TOOLS, []))

    def confirm_no_action(self, task: str, tree: Path) -> Verdict:
        return _verdict(_claude(_prompt("confirm_no_action.md", task), tree, VERDICT_SCHEMA, CONFIRMER_TOOLS, []))


def _verdict(answer: dict[str, Any]) -> Verdict:
    return Verdict(bool(answer["agrees"]), str(answer["reason"]))


def _prompt(name: str, task: str) -> str:
    return files("pr_resolver").joinpath("prompts", name).read_text() + "\n\n" + task


def _claude(prompt: str, tree: Path, schema: dict[str, Any], tools: list[str], denied: list[str]) -> dict[str, Any]:
    command = [
        "claude",
        "-p",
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
    # On stdin, as a conflict's diff can outgrow the argument list.
    done = subprocess.run(command, input=prompt, cwd=tree, capture_output=True, text=True, check=False)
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
