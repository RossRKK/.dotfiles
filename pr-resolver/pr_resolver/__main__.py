"""pr-resolver: an issue as JSON on stdin, its resolution as JSON on stdout."""

import json
import sys

from pr_resolver.agent import ClaudeAgents
from pr_resolver.issue import parse_issue
from pr_resolver.resolution import Failed, Resolution, to_wire
from pr_resolver.resolve import resolve
from pr_resolver.workspace import workspace


def main() -> None:
    print(json.dumps(to_wire(run(sys.stdin.read()))))


def run(text: str) -> Resolution:
    try:
        return resolve(parse_issue(json.loads(text)), workspace, ClaudeAgents())
    except Exception as err:  # noqa: BLE001 - whatever broke is reported to nitpick, not raised into nvim
        return Failed(f"{type(err).__name__}: {err}")


if __name__ == "__main__":
    main()
