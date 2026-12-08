"""A throwaway worktree at the PR's head, so fixes never touch a checkout someone is working in."""

import subprocess
import tempfile
from collections.abc import Iterator
from contextlib import contextmanager
from dataclasses import dataclass
from pathlib import Path

from pr_resolver.issue import PullRequest


class HeadMoved(RuntimeError):
    pass


@contextmanager
def workspace(pr: PullRequest) -> Iterator["Workspace"]:
    repo = Path(pr.dir)
    _git(repo, "fetch", "--quiet", "origin", pr.head_ref, pr.base_ref)
    remote_head = _git(repo, "rev-parse", f"refs/remotes/origin/{pr.head_ref}")
    if remote_head != pr.head_oid:
        raise HeadMoved(f"{pr.head_ref} is at {remote_head[:12]}, not {pr.head_oid[:12]}, where the issue was seen")
    with tempfile.TemporaryDirectory(prefix=f"pr-resolver-{pr.number}-") as scratch:
        tree = Path(scratch) / "tree"
        _git(repo, "worktree", "add", "--quiet", "--detach", str(tree), pr.head_oid)
        try:
            yield Workspace(tree, pr)
        finally:
            _git(repo, "worktree", "remove", "--force", str(tree))


@dataclass(frozen=True)
class Workspace:
    tree: Path
    pr: PullRequest

    def integrate_base(self, rebase: bool, dropping: str | None) -> bool:
        """Bring the base in by rebase or merge, `dropping` the commits up to it; False leaves it stopped on conflicts."""
        base = f"refs/remotes/origin/{self.pr.base_ref}"
        if not rebase:
            command = ["merge", "--no-edit", base]
        elif dropping:
            command = ["rebase", "--onto", base, dropping]
        else:
            command = ["rebase", base]
        return _run(self.tree, *command).returncode == 0

    def mid_integration(self) -> bool:
        git_dir = Path(_git(self.tree, "rev-parse", "--absolute-git-dir"))
        return any((git_dir / name).exists() for name in ("rebase-merge", "rebase-apply", "MERGE_HEAD"))

    def abort_integration(self) -> None:
        for command in (["rebase", "--abort"], ["merge", "--abort"]):
            _run(self.tree, *command)

    def head(self) -> str:
        return _git(self.tree, "rev-parse", "HEAD")

    def diff(self) -> str:
        return _git(self.tree, "diff", f"{self.pr.head_oid}..HEAD")

    def clean(self) -> bool:
        return _git(self.tree, "status", "--porcelain") == ""

    def push(self, rewritten: bool) -> str:
        """Push HEAD to the PR's branch, a rewrite only over the head the issue was seen on."""
        ref = f"refs/heads/{self.pr.head_ref}"
        lease = [f"--force-with-lease={ref}:{self.pr.head_oid}"] if rewritten else []
        _git(self.tree, "push", "--quiet", *lease, "origin", f"HEAD:{ref}")
        return self.head()


def _git(cwd: Path, *args: str) -> str:
    done = _run(cwd, *args)
    if done.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)} failed: {done.stderr.strip()}")
    return done.stdout.strip()


def _run(cwd: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(["git", "-C", str(cwd), *args], capture_output=True, text=True, check=False)
