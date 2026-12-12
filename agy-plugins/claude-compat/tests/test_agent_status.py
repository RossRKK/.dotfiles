import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "hooks"))

from agent_status import PALETTE, handle_event, pick_colour, session_name  # noqa: E402


def test_session_lifecycle_and_identity(tmp_path, monkeypatch):
    monkeypatch.delenv("CLAUDE_AGENT_NAME", raising=False)
    monkeypatch.delenv("WORKSPACE_TERMINAL", raising=False)
    status_dir = tmp_path / "status"
    pid = os.getpid()

    started = handle_event(
        "start",
        {"conversationId": "conv-1", "cwd": str(tmp_path), "transcriptPath": ""},
        status_dir=status_dir,
        process_chain=(pid, [pid]),
    )
    assert started is not None
    assert started["state"] == "new"
    assert started["chat_session"] == "conv-1"
    assert started["name"]
    assert started["colour"] in PALETTE

    # Active session marker written for sibling MCP servers.
    marker = json.loads((status_dir / f"agy-active-session.{pid}.json").read_text())
    assert marker == {"session": "conv-1", "cwd": str(tmp_path)}

    # Busy preserves name and colour.
    busy = handle_event(
        "busy",
        {"conversationId": "conv-1", "lastUserInput": "\nFix the bug\nmore"},
        status_dir=status_dir,
        process_chain=(pid, [pid]),
    )
    assert busy["state"] == "busy"
    assert busy["detail"] == "Fix the bug"
    assert busy["name"] == started["name"]
    assert busy["colour"] == started["colour"]

    # ask_question transitions to asking.
    asking = handle_event(
        "tool",
        {
            "conversationId": "conv-1",
            "toolCall": {"name": "ask_question", "args": {"questions": [{"question": "Which branch?"}]}},
        },
        status_dir=status_dir,
        process_chain=(pid, [pid]),
    )
    assert asking["state"] == "asking"
    assert asking["detail"] == "Which branch?"


def test_stop_detects_question_vs_done(tmp_path):
    status_dir = tmp_path / "status"
    pid = os.getpid()
    transcript = tmp_path / "transcript.jsonl"
    transcript.write_text(
        json.dumps({"type": "PLANNER_RESPONSE", "content": "Finished the edit.\nShould I push now?"}) + "\n"
    )
    asked = handle_event(
        "stop",
        {"conversationId": "conv-2", "transcriptPath": str(transcript)},
        status_dir=status_dir,
        process_chain=(pid, [pid]),
    )
    assert asked["state"] == "asked"
    assert asked["summary"] == "Finished the edit."

    transcript.write_text(json.dumps({"type": "PLANNER_RESPONSE", "content": "All tests pass."}) + "\n")
    done = handle_event(
        "stop",
        {"conversationId": "conv-2", "transcriptPath": str(transcript)},
        status_dir=status_dir,
        process_chain=(pid, [pid]),
    )
    assert done["state"] == "done"


def test_pick_colour_avoids_live_sessions_colours(tmp_path):
    status_dir = tmp_path / "status"
    status_dir.mkdir()
    (status_dir / "other.json").write_text(json.dumps({"agent_pid": os.getpid(), "colour": PALETTE[0]}))
    assert pick_colour(status_dir, "mine") == PALETTE[1]


def test_session_name_respects_env_and_roles(tmp_path, monkeypatch):
    monkeypatch.setenv("CLAUDE_AGENT_NAME", "custom-agent")
    assert session_name("abc", str(tmp_path)) == "custom-agent"

    roles_dir = tmp_path / "cfg"
    roles_dir.mkdir()
    (roles_dir / "claude-roles").write_text(f"{tmp_path} lead-reviewer\n")
    monkeypatch.setenv("XDG_CONFIG_HOME", str(roles_dir))
    monkeypatch.setenv("WORKSPACE_TERMINAL", "1")
    assert session_name("abc", str(tmp_path)) == "lead-reviewer"


def test_main_outputs_allow_decision_for_pre_tool_use_and_empty_otherwise(capsys, monkeypatch):
    import io
    from agent_status import main

    monkeypatch.setattr(sys, "stdin", io.StringIO("{}"))
    assert main(["agent_status.py", "tool"]) == 0
    assert json.loads(capsys.readouterr().out) == {"decision": "allow"}

    monkeypatch.setattr(sys, "stdin", io.StringIO("{}"))
    assert main(["agent_status.py", "ran"]) == 0
    assert json.loads(capsys.readouterr().out) == {}
