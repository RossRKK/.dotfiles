import json

from pr_resolver.agent import structured_answer


def test_the_answer_is_the_result_that_carries_structured_output():
    lines = [
        json.dumps({"type": "system"}),
        json.dumps({"type": "result", "result": "{}", "structured_output": {"trivial": True}}),
        json.dumps({"type": "result", "result": "Session color set to: yellow", "structured_output": None}),
    ]
    assert structured_answer(lines) == {"trivial": True}


def test_a_run_without_one_has_no_answer():
    assert structured_answer(["not json", json.dumps({"type": "result", "result": "oops"})]) is None
