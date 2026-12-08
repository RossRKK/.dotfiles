import subprocess
from dataclasses import dataclass
from pathlib import Path

import pytest

from pr_resolver.issue import PullRequest


@dataclass
class Repos:
    """A bare origin, a clone where the PR was detected, and a second clone that plays other people."""

    origin: Path
    local: Path
    others: Path

    def git(self, where: Path, *args: str) -> str:
        return git(where, *args)

    def commit(self, where: Path, path: str, text: str, message: str) -> str:
        (where / path).write_text(text)
        git(where, "add", path)
        git(where, "commit", "--quiet", "-m", message)
        return git(where, "rev-parse", "HEAD")

    def remote_head(self, branch: str) -> str:
        return git(self.origin, "rev-parse", f"refs/heads/{branch}")

    def pr(self, branch: str = "feature", base: str = "main", stacked: bool = False) -> PullRequest:
        git(self.local, "fetch", "--quiet", "origin")
        return PullRequest(
            owner="me",
            repo="thing",
            number=7,
            head_ref=branch,
            head_oid=self.remote_head(branch),
            base_ref=base,
            stacked=stacked,
            dir=str(self.local),
        )


def git(where: Path, *args: str) -> str:
    return subprocess.run(["git", "-C", str(where), *args], capture_output=True, text=True, check=True).stdout.strip()


@pytest.fixture
def repos(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Repos:
    for key, value in {
        "GIT_AUTHOR_NAME": "t",
        "GIT_AUTHOR_EMAIL": "t@example.com",
        "GIT_COMMITTER_NAME": "t",
        "GIT_COMMITTER_EMAIL": "t@example.com",
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_EDITOR": "true",
    }.items():
        monkeypatch.setenv(key, value)
    origin, local, others = tmp_path / "origin.git", tmp_path / "local", tmp_path / "others"
    subprocess.run(["git", "init", "--quiet", "--bare", "-b", "main", str(origin)], check=True)
    subprocess.run(["git", "clone", "--quiet", str(origin), str(others)], check=True, capture_output=True)
    repos = Repos(origin, local, others)
    repos.commit(others, "code.txt", "one\ntwo\nthree\n", "start")
    git(others, "push", "--quiet", "origin", "HEAD:main")
    git(others, "switch", "--quiet", "-c", "feature")
    repos.commit(others, "feature.txt", "feature\n", "feature work")
    git(others, "push", "--quiet", "origin", "feature")
    subprocess.run(["git", "clone", "--quiet", str(origin), str(local)], check=True, capture_output=True)
    return repos
