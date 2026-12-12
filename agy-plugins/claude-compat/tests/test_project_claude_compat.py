import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "hooks"))

from project_claude_compat import build_system_message  # noqa: E402


def test_discovers_claude_md_skills_commands_and_agents(tmp_path):
    repo = tmp_path / "repo"
    (repo / ".git").mkdir(parents=True)
    (repo / "CLAUDE.md").write_text("# Root instructions\nAlways test.\n")

    sub = repo / "sub"
    sub.mkdir()
    (sub / "CLAUDE.md").write_text("# Sub instructions\n")

    skill = repo / ".claude" / "skills" / "demo-skill"
    skill.mkdir(parents=True)
    (skill / "SKILL.md").write_text("---\nname: demo-skill\ndescription: Does demo things.\n---\n# Demo\n")

    cmd = repo / ".claude" / "commands" / "opsx"
    cmd.mkdir(parents=True)
    (cmd / "apply.md").write_text("---\ndescription: Apply a change.\n---\n# Apply\n")

    agent = repo / ".claude" / "agents"
    agent.mkdir(parents=True)
    (agent / "helper.md").write_text("---\nname: helper\ndescription: Helps out.\n---\n# Helper\n")

    msg = build_system_message({"cwd": str(sub)})
    assert msg is not None
    assert "Root instructions" in msg
    assert "Sub instructions" in msg
    assert msg.index("Root instructions") < msg.index("Sub instructions")
    assert "demo-skill" in msg and "Does demo things." in msg
    assert "/opsx:apply" in msg and "Apply a change." in msg
    assert "helper" in msg and "Helps out." in msg


def test_skips_rules_and_skills_already_loaded_natively_by_agy(tmp_path):
    repo = tmp_path / "repo"
    (repo / ".git").mkdir(parents=True)
    (repo / "AGENTS.md").write_text("Shared instructions\n")
    (repo / "CLAUDE.md").symlink_to("AGENTS.md")

    native_skill = repo / ".agents" / "skills" / "shared"
    native_skill.mkdir(parents=True)
    (native_skill / "SKILL.md").write_text("---\nname: shared\ndescription: Shared.\n---\n")
    (repo / ".claude").mkdir()
    (repo / ".claude" / "skills").symlink_to("../.agents/skills")

    assert build_system_message({"cwd": str(repo)}) is None
