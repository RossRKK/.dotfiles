"""Fix an issue when it's trivial and a second agent agrees; otherwise report it for whoever picks the PR up."""

from collections.abc import Callable
from contextlib import AbstractContextManager

from pr_resolver.agent import Agents, Attempt
from pr_resolver.issue import Conflict, FailingCheck, Issue, PullRequest, Restack, ReviewThread
from pr_resolver.resolution import Fixed, Reported, Resolution
from pr_resolver.workspace import Workspace

REPLY_PREFIX = "claude 🤖 "

type OpenWorkspace = Callable[[PullRequest], AbstractContextManager[Workspace]]


def resolve(issue: Issue, open_workspace: OpenWorkspace, agents: Agents) -> Resolution:
    with open_workspace(issue.pr) as tree:
        match issue:
            case Restack() | Conflict():
                return _integrate_base(issue, tree, agents)
            case FailingCheck() | ReviewThread():
                return _fix(issue, tree, agents)


def _integrate_base(issue: Restack | Conflict, tree: Workspace, agents: Agents) -> Resolution:
    # A stack's PRs are rebased onto the one below; elsewhere a merge keeps the pushed history.
    rebase = isinstance(issue, Restack) or issue.pr.stacked
    # A squash-merged PR below leaves its own commits in this one, to drop rather than replay.
    dropping = issue.old_base_oid if isinstance(issue, Restack) else None
    if not tree.integrate_base(rebase, dropping):
        attempt = agents.attempt(describe(issue, rebase), tree.tree)
        if not attempt.trivial or tree.mid_integration() or not tree.clean():
            tree.abort_integration()
            return Reported(_report(issue, attempt, None))
        verdict = agents.confirm(_confirmation(issue, tree.diff()), tree.tree)
        if not verdict.trivial:
            return Reported(_report(issue, attempt, verdict.reason))
    if tree.head() == issue.pr.head_oid:
        return Reported(_already_on_base(issue))
    return Fixed(tree.push(rewritten=rebase), None)


def _fix(issue: FailingCheck | ReviewThread, tree: Workspace, agents: Agents) -> Resolution:
    attempt = agents.attempt(describe(issue, rebase=False), tree.tree)
    if not attempt.trivial:
        return Reported(_report(issue, attempt, None))
    if tree.head() == issue.pr.head_oid or not tree.clean():
        return Reported(_report(issue, attempt, "the fixer called it trivial but left no clean commit"))
    diff = tree.diff()
    verdict = agents.confirm(_confirmation(issue, diff), tree.tree)
    if not verdict.trivial:
        return Reported(_report(issue, attempt, verdict.reason, diff))
    reply = REPLY_PREFIX + attempt.reply if isinstance(issue, ReviewThread) else None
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
            said = "\n\n".join(f"{c.author}:\n{c.body}" for c in comments)
            return f"{header}\nAn unresolved review thread{where}:\n\n{said}"
        case Conflict() | Restack():
            how = "rebase" if rebase else "merge"
            return (
                f"{header}\nA {how} of origin/{pr.base_ref} stopped on conflicts in this worktree. "
                f"Resolve them and finish the {how} (`git {how} --continue`), or leave it stopped if it isn't trivial."
            )


def _already_on_base(issue: Restack | Conflict) -> str:
    pr = issue.pr
    return (
        f"{describe(issue, rebase=isinstance(issue, Restack) or pr.stacked)}\n\n"
        f"Nothing to do: {pr.head_oid[:12]} already contains origin/{pr.base_ref} and merges onto it cleanly, "
        f"so GitHub's conflict flag is stale. A new push, or changing the PR's base and back, makes GitHub "
        f"check again."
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
