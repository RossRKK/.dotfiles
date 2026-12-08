import json
import subprocess
from pathlib import Path

import pytest

from pr_resolver.agent import ATTEMPT_SCHEMA, _claude, structured_answer


def test_the_answer_is_the_result_that_carries_structured_output():
    lines = [
        json.dumps({"type": "system"}),
        json.dumps({"type": "result", "result": "{}", "structured_output": {"trivial": True}}),
        json.dumps({"type": "result", "result": "Session color set to: yellow", "structured_output": None}),
    ]
    assert structured_answer(lines) == {"trivial": True}


def test_a_run_without_one_has_no_answer():
    assert structured_answer(["not json", json.dumps({"type": "result", "result": "oops"})]) is None


def test_the_prompt_goes_on_stdin_however_long(monkeypatch: pytest.MonkeyPatch, tmp_path: Path):
    ran = {}

    def run(command, **kwargs):
        ran.update(command=command, **kwargs)
        out = json.dumps({"type": "result", "structured_output": {"ok": True}})
        return subprocess.CompletedProcess(command, 0, out, "")

    monkeypatch.setattr(subprocess, "run", run)
    huge = "x" * 4_000_000
    assert _claude(huge, tmp_path, ATTEMPT_SCHEMA, ["Read"], []) == {"ok": True}
    assert ran["input"] == huge and huge not in ran["command"]
