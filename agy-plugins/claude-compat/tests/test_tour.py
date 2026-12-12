import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "hooks"))
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "mcp"))

from tour_progress import check_progress, format_ranges  # noqa: E402
from tour_server import handle_end, handle_rpc, handle_show  # noqa: E402


def test_format_ranges():
    assert format_ranges([1, 2, 3, 5, 7, 8]) == "1-3, 5, 7-8"


def test_tour_show_progress_and_end(tmp_path):
    sample = tmp_path / "main.py"
    sample.write_text("print('hi')\n")
    calls = []

    def fake_nvim(server, fn, arg):
        calls.append((server, fn, arg))
        return None

    is_err, msg = handle_show(
        {"title": "Walkthrough", "steps": [{"file": "main.py", "line": 1, "description": "Entry point"}]},
        server="/tmp/nvim.sock",
        session_ctx=("conv-9", str(tmp_path)),
        state_home=tmp_path,
        nvim_caller=fake_nvim,
    )
    assert not is_err
    assert 'Showing tour "Walkthrough", 1 steps' in msg
    assert calls[0][1] == "show"
    tour_id = calls[0][2]["id"]
    report_path = Path(calls[0][2]["report"])

    # Simulate nvim writing an active progress report.
    report_path.write_text(json.dumps({"id": tour_id, "status": "active", "current": 1, "visited": [1]}))
    assert check_progress("conv-9", state_home=tmp_path) == 'tour "Walkthrough": on step 1 of 1, visited 1.'

    # Simulate user dismissing the tour in nvim.
    report_path.write_text(json.dumps({"id": tour_id, "status": "dismissed", "visited": [1]}))
    assert check_progress("conv-9", state_home=tmp_path) == 'The user dismissed tour "Walkthrough".'
    assert check_progress("conv-9", state_home=tmp_path) is None

    # End when no tour is active.
    is_err, end_msg = handle_end(
        server="/tmp/nvim.sock",
        session_ctx=("conv-9", str(tmp_path)),
        state_home=tmp_path,
        nvim_caller=fake_nvim,
    )
    assert not is_err
    assert end_msg == "No tour was showing."


def test_mcp_rpc_initialize_and_list_tools():
    init = handle_rpc({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {}})
    assert init["result"]["serverInfo"]["name"] == "tour"
    listed = handle_rpc({"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
    assert [t["name"] for t in listed["result"]["tools"]] == ["show", "end"]
