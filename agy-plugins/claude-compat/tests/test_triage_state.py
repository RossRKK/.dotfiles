import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "hooks"))

from triage_state import check_news, describe  # noqa: E402


def test_describe_groups_by_priority():
    review = {
        "root": "/repo",
        "base": "main",
        "label": "PR #1",
        "files": [
            {"rel": "ok.py", "status": "approved"},
            {"rel": "bad.py", "status": "rejected"},
            {"rel": "new.py", "status": "changed"},
        ],
    }
    text = describe(review)
    assert text.startswith("triage: reviewing this repo against main (PR #1), 3 files: 1 rejected, 1 not reviewed yet, 1 approved.")
    assert text.index("rejected: bad.py") < text.index("approved: ok.py")


def test_check_news_reports_only_on_change(tmp_path):
    state = {"root": "/repo", "base": "main", "files": [{"rel": "a.py", "status": "changed"}]}

    first = check_news("s1", "/repo", server="/tmp/nvim.sock", state_dir=tmp_path, fetcher=lambda s, c: state)
    assert first is not None and "a.py" in first

    # Unchanged: silent.
    assert check_news("s1", "/repo", server="/tmp/nvim.sock", state_dir=tmp_path, fetcher=lambda s, c: state) is None

    # Turned off: reports once, then silent.
    off = check_news("s1", "/repo", server="/tmp/nvim.sock", state_dir=tmp_path, fetcher=lambda s, c: None)
    assert off is not None and "review mode is now off" in off
    assert check_news("s1", "/repo", server="/tmp/nvim.sock", state_dir=tmp_path, fetcher=lambda s, c: None) is None
