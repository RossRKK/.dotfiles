#!/usr/bin/env python3
"""Print a link to a line of a file in a pull request's diff.

GitHub anchors each file in a PR's "Files changed" tab as diff-<sha256 of its
path>, and a line on the new side of the diff as R<line>.
"""

import hashlib
import sys


def main() -> None:
    if len(sys.argv) != 5:
        sys.exit("usage: diff-link.py OWNER/REPO PR_NUMBER PATH LINE")
    repo, pr_number, path, line = sys.argv[1:]
    print(diff_link(repo, int(pr_number), path, int(line)))


def diff_link(repo: str, pr_number: int, path: str, line: int) -> str:
    anchor = hashlib.sha256(path.encode()).hexdigest()
    return f"https://github.com/{repo}/pull/{pr_number}/files#diff-{anchor}R{line}"


if __name__ == "__main__":
    main()
