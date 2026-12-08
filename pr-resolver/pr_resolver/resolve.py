"""Fix an issue when it's trivial, or clear it when nothing can be done, each only when a second agent agrees;
otherwise report it for whoever picks the PR up."""

from collections.abc import Callable, Sequence
from contextlib import AbstractContextManager

from pr_resolver.agent import Agents, Attempt, Outcome
from pr_resolver.issue import (
    Comment,
    Conflict,
    FailingCheck,
    Issue,
    PullRequest,
    Restack,
    ReviewThread,
    TopLevelComment,
)
from pr_resolver.resolution import Fixed, NoAction, Reported, Resolution
from pr_resolver.workspace import Workspace

REPLY_PREFIX = "claude 🤖 "

type OpenWorkspace = Callable[[PullRequest], AbstractContextManager[Workspace]]
# An issue a commit on top of the PR's head fixes, if anything does.
type Fixable = FailingCheck | ReviewThread | TopLevelComment


def resolve(issue: Issue, open_workspace: OpenWorkspace, agents: Agents) -> Resolution:
    with open_workspace(issue.pr) as tree:
        match issue:
            case Restack() | Conflict():
                return _integrate_base(issue, tree, agents)
            case FailingCheck() | ReviewThread() | TopLevelComment():
                return _fix(issue, tree, agents)


def _integrate_base(issue: Restack | Conflict, tree: Workspace, agents: Agents) -> Resolution:
    # A stack's PRs are rebased onto the one below; elsewhere a merge keeps the pushed history.
    rebase = isinstance(issue, Restack) or issue.pr.stacked
    # A squash-merged PR below leaves its own commits in this one, to drop rather than replay.
    dropping = issue.old_base_oid if isinstance(issue, Restack) else None
    if not tree.integrate_base(rebase, dropping):
        attempt = agents.attempt(describe(issue, rebase), tree.tree)
        # Conflicts git couldn't settle always need a change, so only a fix will do.
        if attempt.outcome is not Outcome.FIXED or tree.mid_integration() or not tree.clean():
            tree.abort_integration()
            return Reported(_report(issue, attempt, None))
        verdict = agents.confirm_fix(_confirmation(issue, tree.diff()), tree.tree)
        if not verdict.agrees:
            return Reported(_report(issue, attempt, verdict.reason))
    if tree.head() == issue.pr.head_oid:
        return NoAction(_already_on_base(issue))
    return Fixed(tree.push(rewritten=rebase), None)


def _fix(issue: Fixable, tree: Workspace, agents: Agents) -> Resolution:
    attempt = agents.attempt(describe(issue, rebase=False), tree.tree)
    match attempt.outcome:
        case Outcome.NEEDS_PERSON:
            return Reported(_report(issue, attempt, None))
        case Outcome.NO_ACTION:
            return _no_action(issue, attempt, tree, agents)
        case Outcome.FIXED:
            return _push_fix(issue, attempt, tree, agents)


def _no_action(issue: Fixable, attempt: Attempt, tree: Workspace, agents: Agents) -> Resolution:
    verdict = agents.confirm_no_action(f"{describe(issue, rebase=False)}\n\n{attempt.report}", tree.tree)
    if not verdict.agrees:
        return Reported(_report(issue, attempt, f"the fixer said no action was needed, but: {verdict.reason}"))
    return NoAction(attempt.report)


def _push_fix(issue: Fixable, attempt: Attempt, tree: Workspace, agents: Agents) -> Resolution:
    if tree.head() == issue.pr.head_oid or not tree.clean():
        return Reported(_report(issue, attempt, "the fixer called it trivial but left no clean commit"))
    diff = tree.diff()
    match issue:
        case FailingCheck():
            reply = None
        case ReviewThread() | TopLevelComment():
            # The prefix alone would post an empty signed reply.
            if not attempt.reply.strip():
                return Reported(_report(issue, attempt, "the fixer wrote no reply to post", diff))
            reply = REPLY_PREFIX + attempt.reply
    verdict = agents.confirm_fix(_confirmation(issue, diff), tree.tree)
    if not verdict.agrees:
        return Reported(_report(issue, attempt, verdict.reason, diff))
    return Fixed(tree.push(rewritten=False), reply)


def describe(issue: Issue, rebase: bool) -> str:
    """The task as the fixer reads it."""
    pr = issue.pr
    header = f"PR {pr.owner}/{pr.repo}#{pr.number}, branch {pr.head_ref} onto {pr.base_ref}."
    match issue:
        case FailingCheck(name=name, url=url):
            return f"{header}\nThe check {name!r} fails on {pr.head_oid}." + (f" Its run: {url}" if url else "")
        case ReviewThread(path=path, line=line, comments=comments):
            where = f" on {path}" + (f":{line}" if line else "") if path else ""
            return f"{header}\nAn unresolved review thread{where}:\n\n{_said(comments)}"
        case TopLevelComment(comment=comment, after=after):
            later = f"\n\nThe comments after it on the PR:\n\n{_said(after)}" if after else ""
            return (
                f"{header}\nA comment on the PR, not on a line of code. It may ask for nothing "
                f"(a status summary, a bot's control) or may already have been dealt with.\n\n{_said([comment])}{later}"
            )
        case Conflict() | Restack():
            how = "rebase" if rebase else "merge"
            return (
                f"{header}\nA {how} of origin/{pr.base_ref} stopped on conflicts in this worktree. "
                f"Resolve them and finish the {how} (`git {how} --continue`), or leave it stopped if it isn't trivial."
            )


def _said(comments: Sequence[Comment]) -> str:
    return "\n\n".join(f"{c.author}:\n{c.body}" for c in comments)


def _already_on_base(issue: Restack | Conflict) -> str:
    pr = issue.pr
    return (
        f"{describe(issue, rebase=isinstance(issue, Restack) or pr.stacked)}\n\n"
        f"No action needed: {pr.head_oid[:12]} already contains origin/{pr.base_ref} and merges onto it "
        f"cleanly, so GitHub's conflict flag is stale. GitHub checks again on the next push."
    )


def _confirmation(issue: Issue, diff: str) -> str:
    return f"{describe(issue, rebase=False)}\n\nThe fix, against the PR's head:\n\n```diff\n{diff}\n```"


def _report(issue: Issue, attempt: Attempt, rejected: str | None, diff: str | None = None) -> str:
    parts = [describe(issue, rebase=isinstance(issue, Restack) or issue.pr.stacked), attempt.report or attempt.summary]
    if rejected:
        parts.append(f"A fix was attempted but not pushed: {rejected}")
    if diff:
        parts.append(f"The attempted fix:\n\n```diff\n{diff}\n```")
    return "\n\n".join(parts)
