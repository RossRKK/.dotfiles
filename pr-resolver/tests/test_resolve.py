import subprocess
from collections.abc import Callable
from dataclasses import dataclass, field
from pathlib import Path

import pytest
from conftest import Repos, git

from pr_resolver.__main__ import run
from pr_resolver.agent import Attempt, Outcome, Verdict
from pr_resolver.issue import Comment, Conflict, FailingCheck, Restack, ReviewThread, TopLevelComment
from pr_resolver.resolution import Failed, Fixed, NoAction, Reported
from pr_resolver.resolve import resolve
from pr_resolver.workspace import HeadMoved, workspace

TRIVIAL = Attempt(Outcome.FIXED, "fixed the typo", "Fixed the typo.", "")
NOT_TRIVIAL = Attempt(Outcome.NEEDS_PERSON, "", "", "Needs a design decision about retries.")
OUTSIDE_THE_CODE = Attempt(Outcome.NO_ACTION, "", "", "The review action's OAuth token was revoked.")


@dataclass
class FakeAgents:
    """Stands in for the two Claude runs: `work` is what the fixer does to the worktree."""

    attempt_result: Attempt = TRIVIAL
    verdict: Verdict = field(default_factory=lambda: Verdict(True, "agreed"))
    work: Callable[[Path], None] = lambda tree: None
    tasks: list[str] = field(default_factory=list)
    confirmed: list[str] = field(default_factory=list)

    def attempt(self, task: str, tree: Path) -> Attempt:
        self.tasks.append(task)
        self.work(tree)
        return self.attempt_result

    def confirm_fix(self, task: str, tree: Path) -> Verdict:
        self.confirmed.append(task)
        return self.verdict

    def confirm_no_action(self, task: str, tree: Path) -> Verdict:
        self.confirmed.append(task)
        return self.verdict


def fix_typo(tree: Path) -> None:
    (tree / "feature.txt").write_text("feature, fixed\n")
    git(tree, "commit", "--quiet", "-am", "fix typo")


def check(repos: Repos, **pr) -> FailingCheck:
    return FailingCheck(repos.pr(**pr), "lint", None)


# --- failing checks and review threads


def test_a_trivial_fix_the_second_agent_confirms_is_pushed(repos: Repos):
    issue = check(repos)
    result = resolve(issue, workspace, FakeAgents(work=fix_typo))
    assert result == Fixed(repos.remote_head("feature"), None)
    assert git(repos.origin, "rev-parse", "feature^") == issue.pr.head_oid


def test_a_fixed_thread_gets_a_reply_signed_by_claude(repos: Repos):
    issue = ReviewThread(repos.pr(), "T1", "feature.txt", 1, (Comment("rev", "typo here"),))
    agents = FakeAgents(work=fix_typo)
    result = resolve(issue, workspace, agents)
    assert result == Fixed(repos.remote_head("feature"), "claude 🤖 Fixed the typo.")
    assert "typo here" in agents.tasks[0] and "feature.txt:1" in agents.tasks[0]


def test_a_fixed_top_level_comment_gets_a_reply_signed_by_claude_the_fixer_seeing_what_came_after_it(repos: Repos):
    issue = TopLevelComment(repos.pr(), Comment("claude", "- [ ] stale doc"), (Comment("pat", "agreed, please fix"),))
    agents = FakeAgents(work=fix_typo)
    result = resolve(issue, workspace, agents)
    assert result == Fixed(repos.remote_head("feature"), "claude 🤖 Fixed the typo.")
    assert "stale doc" in agents.tasks[0] and "The comments after it" in agents.tasks[0]
    assert "agreed, please fix" in agents.tasks[0]


def test_a_top_level_comment_asking_for_nothing_is_cleared_once_the_second_agent_agrees(repos: Repos):
    issue = TopLevelComment(repos.pr(), Comment("mergify", "- [ ] Queue this pull request"), ())
    agents = FakeAgents(attempt_result=Attempt(Outcome.NO_ACTION, "", "", "A merge-queue control, not a review."))
    result = resolve(issue, workspace, agents)
    assert result == NoAction("A merge-queue control, not a review.")
    assert "The comments after it" not in agents.tasks[0]
    assert repos.remote_head("feature") == issue.pr.head_oid


@pytest.mark.parametrize(
    "issue_of",
    [
        lambda pr: ReviewThread(pr, "T1", "feature.txt", 1, (Comment("rev", "typo here"),)),
        lambda pr: TopLevelComment(pr, Comment("claude", "- [ ] stale doc"), ()),
    ],
)
def test_a_fix_without_a_reply_for_its_thread_or_comment_is_reported_and_not_pushed(repos: Repos, issue_of):
    issue = issue_of(repos.pr())
    silent = Attempt(Outcome.FIXED, "fixed the typo", "  ", "")
    result = resolve(issue, workspace, FakeAgents(attempt_result=silent, work=fix_typo))
    assert isinstance(result, Reported) and "no reply" in result.report
    assert repos.remote_head("feature") == issue.pr.head_oid


def test_a_fix_the_second_agent_rejects_is_reported_with_its_diff_and_not_pushed(repos: Repos):
    issue = check(repos)
    result = resolve(issue, workspace, FakeAgents(work=fix_typo, verdict=Verdict(False, "changes behaviour")))
    assert isinstance(result, Reported)
    assert "changes behaviour" in result.report and "+feature, fixed" in result.report
    assert repos.remote_head("feature") == issue.pr.head_oid


def test_an_issue_the_fixer_calls_non_trivial_is_reported_without_a_second_agent(repos: Repos):
    agents = FakeAgents(attempt_result=NOT_TRIVIAL)
    result = resolve(check(repos), workspace, agents)
    assert isinstance(result, Reported) and "design decision" in result.report
    assert agents.confirmed == []


def test_an_issue_outside_the_code_the_second_agent_agrees_needs_no_action_is_cleared(repos: Repos):
    issue = check(repos)
    agents = FakeAgents(attempt_result=OUTSIDE_THE_CODE)
    result = resolve(issue, workspace, agents)
    assert result == NoAction("The review action's OAuth token was revoked.")
    assert "OAuth token was revoked" in agents.confirmed[0]
    assert repos.remote_head("feature") == issue.pr.head_oid


def test_a_no_action_the_second_agent_disputes_is_reported(repos: Repos):
    agents = FakeAgents(attempt_result=OUTSIDE_THE_CODE, verdict=Verdict(False, "the test really fails"))
    result = resolve(check(repos), workspace, agents)
    assert isinstance(result, Reported) and "the test really fails" in result.report


def test_a_trivial_claim_without_a_commit_is_reported(repos: Repos):
    issue = check(repos)
    result = resolve(issue, workspace, FakeAgents())
    assert isinstance(result, Reported) and "no clean commit" in result.report
    assert repos.remote_head("feature") == issue.pr.head_oid


# --- restacks and conflicts


def test_a_restack_that_rebases_cleanly_force_pushes_over_the_seen_head_without_agents(repos: Repos):
    git(repos.others, "switch", "--quiet", "main")
    base = repos.commit(repos.others, "other.txt", "below\n", "the PR below moves on")
    git(repos.others, "push", "--quiet", "origin", "main")
    issue = Restack(repos.pr(stacked=True), base, None)
    agents = FakeAgents()
    result = resolve(issue, workspace, agents)
    assert result == Fixed(repos.remote_head("feature"), None)
    assert git(repos.origin, "rev-parse", "feature^") == base
    assert agents.tasks == []


def test_a_restack_after_the_pr_below_was_squash_merged_drops_its_commits(repos: Repos):
    git(repos.others, "switch", "--quiet", "-c", "below", "main")
    below = repos.commit(repos.others, "code.txt", "one\nTWO\nthree\n", "the PR below")
    git(repos.others, "push", "--quiet", "origin", "below")
    git(repos.others, "switch", "--quiet", "-C", "feature", "below")
    repos.commit(repos.others, "feature.txt", "feature\n", "feature on top")
    git(repos.others, "push", "--quiet", "--force", "origin", "feature")
    git(repos.others, "switch", "--quiet", "main")
    repos.commit(repos.others, "code.txt", "one\nTWO\nthree\n", "the PR below, squashed")
    repos.commit(repos.others, "code.txt", "one\nTWO\nthree\nfour\n", "main moves on over it")
    git(repos.others, "push", "--quiet", "origin", "main")
    issue = Restack(repos.pr(), repos.remote_head("main"), below)
    agents = FakeAgents()
    result = resolve(issue, workspace, agents)
    assert isinstance(result, Fixed) and agents.tasks == []
    assert git(repos.origin, "log", "--format=%s", "main..feature") == "feature on top"


def test_a_conflict_github_reports_on_a_branch_already_on_its_base_needs_no_action(repos: Repos):
    issue = Conflict(repos.pr(stacked=True))
    agents = FakeAgents()
    result = resolve(issue, workspace, agents)
    assert isinstance(result, NoAction) and "stale" in result.reason
    assert repos.remote_head("feature") == issue.pr.head_oid
    assert agents.tasks == []


def test_a_conflict_off_a_stack_is_merged_not_rewritten(repos: Repos):
    git(repos.others, "switch", "--quiet", "main")
    base = repos.commit(repos.others, "other.txt", "elsewhere\n", "main moves on")
    git(repos.others, "push", "--quiet", "origin", "main")
    issue = Conflict(repos.pr())
    result = resolve(issue, workspace, FakeAgents())
    assert isinstance(result, Fixed)
    parents = git(repos.origin, "rev-list", "--parents", "-n1", "feature").split()[1:]
    assert parents == [issue.pr.head_oid, base]


def conflicting_base(repos: Repos) -> None:
    git(repos.others, "switch", "--quiet", "main")
    repos.commit(repos.others, "feature.txt", "main's\n", "main edits the same line")
    git(repos.others, "push", "--quiet", "origin", "main")


def resolve_conflict(tree: Path) -> None:
    (tree / "feature.txt").write_text("feature and main's\n")
    git(tree, "add", "feature.txt")
    git(tree, "rebase", "--continue")


def test_a_stacked_conflict_the_fixer_resolves_and_the_second_agent_confirms_is_force_pushed(repos: Repos):
    conflicting_base(repos)
    agents = FakeAgents(work=resolve_conflict)
    result = resolve(Conflict(repos.pr(stacked=True)), workspace, agents)
    assert result == Fixed(repos.remote_head("feature"), None)
    assert git(repos.origin, "show", "feature:feature.txt") == "feature and main's"
    assert "rebase" in agents.tasks[0] and "+feature and main's" in agents.confirmed[0]


@pytest.mark.parametrize("attempt", [NOT_TRIVIAL, OUTSIDE_THE_CODE])
def test_a_conflict_the_fixer_leaves_is_reported_and_the_rebase_abandoned(repos: Repos, attempt: Attempt):
    conflicting_base(repos)
    issue = Conflict(repos.pr(stacked=True))
    result = resolve(issue, workspace, FakeAgents(attempt_result=attempt))
    assert isinstance(result, Reported)
    assert repos.remote_head("feature") == issue.pr.head_oid


# --- the workspace


def test_the_worktree_is_removed_afterwards(repos: Repos):
    resolve(check(repos), workspace, FakeAgents(attempt_result=NOT_TRIVIAL))
    assert git(repos.local, "worktree", "list").count("\n") == 0


def test_a_head_that_moved_since_detection_is_left_alone(repos: Repos):
    issue = check(repos)
    git(repos.others, "switch", "--quiet", "feature")
    repos.commit(repos.others, "feature.txt", "newer\n", "someone pushed")
    git(repos.others, "push", "--quiet", "origin", "feature")
    with pytest.raises(HeadMoved):
        resolve(issue, workspace, FakeAgents(work=fix_typo))


def test_a_rewrite_never_overwrites_a_push_made_while_it_worked(repos: Repos):
    git(repos.others, "switch", "--quiet", "main")
    repos.commit(repos.others, "other.txt", "below\n", "the PR below moves on")
    git(repos.others, "push", "--quiet", "origin", "main")
    issue = Restack(repos.pr(stacked=True), "unused", None)

    def racing_open(pr):
        manager = workspace(pr)
        tree = manager.__enter__()
        git(repos.others, "switch", "--quiet", "feature")
        racing = repos.commit(repos.others, "late.txt", "late\n", "pushed meanwhile")
        git(repos.others, "push", "--quiet", "origin", "feature")

        class Manager:
            def __enter__(self):
                return tree

            def __exit__(self, *exc):
                return manager.__exit__(*exc)

        racing_open.racing = racing
        return Manager()

    with pytest.raises(RuntimeError, match="push"):
        resolve(issue, racing_open, FakeAgents())
    assert repos.remote_head("feature") == racing_open.racing


# --- the command


def test_a_bad_issue_comes_back_as_a_failure_not_a_crash():
    result = run('{"kind": "dance"}')
    assert isinstance(result, Failed) and result.error.startswith("IssueError")


def test_the_command_reads_an_issue_and_prints_a_resolution():
    done = subprocess.run(["python", "-m", "pr_resolver"], input="not json", capture_output=True, text=True, check=True)
    assert done.stdout.startswith('{"kind": "failed"')
