import json
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))

import transcripts  # noqa: E402


def test_list_skips_programs_temp_dirs_and_subagents(tmp_path):
    projects = tmp_path / "projects"
    write_transcript(projects / "ionics" / "human.jsonl", [user("hello", "10:00")])
    write_transcript(projects / "resolver" / "bot.jsonl", [user("fix CI", "10:00", entrypoint="sdk-cli")])
    write_transcript(projects / "scratch" / "test.jsonl", [user("hi", "10:00", cwd="/tmp")])
    write_transcript(projects / "ionics" / "human" / "subagents" / "agent.jsonl", [user("sub", "10:00")])

    pending = list(transcripts.list_pending(projects, dreamed_by_session={}))

    assert [c.session_id for c in pending] == ["human"]


def test_list_skips_a_transcript_without_timestamps(tmp_path):
    projects = tmp_path / "projects"
    write_transcript(projects / "p" / "stampless.jsonl", [{k: v for k, v in user("hi", "10:00").items() if k != "timestamp"}])
    write_transcript(projects / "p" / "fine.jsonl", [user("hi", "10:00")])

    assert [c.session_id for c in transcripts.list_pending(projects, dreamed_by_session={})] == ["fine"]


def test_list_drops_conversations_dreamed_to_their_end_but_keeps_new_turns(tmp_path):
    projects = tmp_path / "projects"
    write_transcript(projects / "p" / "done.jsonl", [user("old", "10:00")])
    write_transcript(projects / "p" / "grown.jsonl", [user("old", "10:00"), user("new", "11:00")])
    knowledge_base = tmp_path / "kb"
    git(knowledge_base, "init", "-q")
    git(
        knowledge_base,
        "commit", "-q", "--allow-empty", "-m", "Dream",
        "-m", f"Dream-Session: done {stamp('10:00')}\nDream-Session: grown {stamp('10:00')}",
    )

    dreamed_by_session = transcripts.get_dreamed_until(knowledge_base)
    pending = list(transcripts.list_pending(projects, dreamed_by_session))

    assert [(c.session_id, c.new_text_chars) for c in pending] == [("grown", len("new"))]


def test_ledger_commit_records_every_conversation(tmp_path):
    knowledge_base = tmp_path / "kb"
    git(knowledge_base, "init", "-q")
    pending = [{"session_id": "a", "end": stamp("10:00")}, {"session_id": "b", "end": stamp("11:00")}]
    (tmp_path / "message").write_text(transcripts.render_ledger("Dream", pending))

    git(knowledge_base, "commit", "-q", "--allow-empty", "-F", str(tmp_path / "message"))

    assert transcripts.get_dreamed_until(knowledge_base) == {"a": stamp("10:00"), "b": stamp("11:00")}


def test_slug_names_the_dates_the_conversation_spans():
    conversation = transcripts.Conversation(
        session_id="0088bb2b-ea7d", path="", cwd="", title=None,
        start="2026-12-17T23:00:00Z", end="2026-12-18T01:00:00Z", dreamed_until=None, new_text_chars=1,
    )

    assert conversation.slug == "2026-12-17_2026-12-18_0088bb2b"


def test_digest_keeps_messages_and_cuts_tool_output_and_pastes():
    records = [
        user("<local-command-caveat>", "09:00", isMeta=True),
        user("<command-name>/color</command-name>", "09:30"),
        user("x" * (transcripts.PASTE_CHARS + 10), "10:00"),
        assistant([{"type": "thinking", "thinking": "private"}, {"type": "text", "text": "On it."}], "10:01"),
        assistant([{"type": "tool_use", "id": "b", "name": "Bash", "input": {"description": "List files"}}], "10:02"),
        user([{"type": "tool_result", "tool_use_id": "b", "content": "y" * 1000}], "10:03"),
        assistant([{"type": "tool_use", "id": "a", "name": "Agent", "input": {"prompt": "go"}}], "10:04"),
        user([{"type": "tool_result", "tool_use_id": "a", "content": [{"type": "text", "text": "z" * 1000}]}], "10:05"),
    ]

    digest = "".join(transcripts.render_digest(iter(records), after=None, until=None))

    assert "caveat" not in digest and "private" not in digest and "/color" not in digest
    assert "On it." in digest
    assert "10 more characters pasted" in digest
    assert "→ Bash: List files" in digest
    assert f"← {'y' * transcripts.RESULT_CHARS}…" in digest
    assert f"← {'z' * 1000}\n" in digest


def test_digest_keeps_only_turns_between_after_and_until():
    records = [user("old", "10:00"), user("new", "11:00"), user("next run", "12:00")]

    digest = "".join(transcripts.render_digest(iter(records), after=stamp("10:00"), until=stamp("11:00")))

    assert "new" in digest and "old" not in digest and "next run" not in digest


def test_group_files_knowledge_by_area_oldest_first(tmp_path):
    extracts = tmp_path / "extracts"
    extracts.mkdir()
    (extracts / "2026-12-02_2026-12-02_bbbbbbbb.md").write_text(
        "## Knowledge\n\n### ionics/projects/honcho/slot-api\n\nlater fact\n\n"
        "## Instructions\n\n- keep it short\n\n## Memory\n\n"
    )
    (extracts / "2026-12-01_2026-12-01_aaaaaaaa.md").write_text(
        "## Knowledge\n\n### ionics/projects/honcho\n\nearlier fact\n\n### work\n\nteam fact\n"
    )

    groups = transcripts.group_extracts(sorted(extracts.glob("*.md")))

    honcho = groups["ionics__projects__honcho.md"]
    assert [s.splitlines()[0] for s in honcho] == [
        "## Knowledge: ionics/projects/honcho · 2026-12-01_2026-12-01_aaaaaaaa",
        "## Knowledge: ionics/projects/honcho/slot-api · 2026-12-02_2026-12-02_bbbbbbbb",
    ]
    assert "team fact" in groups["work.md"][0]
    assert groups["_instructions-and-memory.md"] == [
        "## Instructions · 2026-12-02_2026-12-02_bbbbbbbb\n\n- keep it short\n"
    ]


def test_group_puts_a_long_conversation_after_one_that_ended_before_it(tmp_path):
    long = tmp_path / "2026-12-01_2026-12-10_aaaaaaaa.md"
    short = tmp_path / "2026-12-05_2026-12-05_bbbbbbbb.md"
    for extract in (long, short):
        extract.write_text(f"## Knowledge\n\n### work\n\nfrom {extract.stem}\n")

    groups = transcripts.group_extracts([long, short])

    assert ["bbbbbbbb" in s for s in groups["work.md"]] == [True, False]


def test_group_reads_decorated_headings_and_repo_prefixed_paths(tmp_path):
    extract = tmp_path / "2026-12-01_2026-12-01_aaaaaaaa.md"
    extract.write_text("## Knowledge:\n\n### `~/knowledge-base/work`\n\nteam fact\n\n## Memory (none)\n")

    groups = transcripts.group_extracts([extract])

    assert list(groups) == ["work.md"]


def test_group_leaves_a_nested_area_to_its_own_writer(tmp_path):
    extract = tmp_path / "extracts" / "2026-12-01_2026-12-01_aaaaaaaa.md"
    extract.parent.mkdir()
    extract.write_text(
        "## Knowledge\n\n### ionics\n\nrepo fact\n\n### ionics/projects/honcho\n\nhoncho fact\n\n"
        "### ionics/systems/qa1\n\nsystem fact\n\n## Instructions\n\n- keep it short\n"
    )

    transcripts.write_groups(transcripts.group_extracts([extract]), tmp_path / "grouped")

    writers = json.loads((tmp_path / "grouped" / "_writers.json").read_text())
    assert writers == [
        {"input": "ionics.md", "owns": "ionics", "leave_alone": ["ionics/projects/honcho", "ionics/systems/qa1"]},
        {"input": "ionics__projects__honcho.md", "owns": "ionics/projects/honcho", "leave_alone": []},
        {"input": "ionics__systems__qa1.md", "owns": "ionics/systems/qa1", "leave_alone": []},
    ]


def stamp(time_of_day: str) -> str:
    return f"2026-12-01T{time_of_day}:00.000Z"


def user(content, time_of_day, entrypoint="agentic-nvim", cwd="/home/ross/ionics", **extra):
    message = {"role": "user", "content": content}
    return {"type": "user", "timestamp": stamp(time_of_day), "entrypoint": entrypoint, "cwd": cwd, "message": message} | extra


def assistant(content, time_of_day):
    return {"type": "assistant", "timestamp": stamp(time_of_day), "message": {"role": "assistant", "content": content}}


def write_transcript(path: Path, records: list[dict]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("".join(json.dumps(record) + "\n" for record in records))


def git(repo: Path, *args: str) -> None:
    repo.mkdir(parents=True, exist_ok=True)
    identity = ["-c", "user.name=t", "-c", "user.email=t@t"]
    subprocess.run(["git", "-C", str(repo), *identity, *args], check=True)
