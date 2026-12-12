import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from convert_agents import convert_agent_text, convert_directory, map_tools, parse_frontmatter  # noqa: E402


def test_map_tools_from_explicit_claude_tools():
    assert map_tools({"tools": "Bash"}) == ["run_command", "manage_task"]
    assert map_tools({"tools": "Read, Grep, Edit"}) == ["read_file", "edit_file"]


def test_map_tools_from_disallowed_tools():
    assert map_tools({"disallowedTools": "Edit, Write, NotebookEdit"}) == [
        "read_file",
        "run_command",
        "manage_task",
        "search_web",
    ]


def test_convert_agent_text_preserves_body_and_sets_agy_frontmatter():
    src = (
        "---\n"
        "name: post-process-review\n"
        "description: Reviews code.\n"
        "color: blue\n"
        "model: haiku\n"
        "disallowedTools: Edit, Write, NotebookEdit\n"
        "---\n\n"
        "# Code review\n\nBody text.\n"
    )
    name, out = convert_agent_text(src, "fallback")
    assert name == "post-process-review"
    meta, body = parse_frontmatter(out)
    assert meta["name"] == "post-process-review"
    assert meta["subagent"] == "true"
    assert meta["mainAgent"] == "false"
    assert "color" not in meta
    assert "model" not in meta
    assert "  - read_file\n" in out
    assert "  - edit_file\n" not in out
    assert body.strip() == "# Code review\n\nBody text."


def test_convert_directory_converts_all_markdown_files(tmp_path):
    src = tmp_path / "src"
    dst = tmp_path / "dst"
    src.mkdir()
    (src / "reviewer.md").write_text("---\nname: reviewer\ndescription: Checks.\n---\nBody\n")
    written = convert_directory(src, dst)
    assert [p.name for p in written] == ["reviewer.md"]
    assert (dst / "reviewer.md").is_file()
