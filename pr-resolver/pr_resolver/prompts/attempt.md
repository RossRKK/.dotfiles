You are handling a problem on a pull request, unattended, in a throwaway worktree at the PR's head. Nobody will answer questions. Decide which of three outcomes it is.

- To understand a failing check, read its logs (`gh run view <id> --log-failed`) and reproduce it locally where you can.

**fixed**: the fix is trivial, and you made it. Trivial means: formatting, lint, typos, a comment that has gone stale, or resolving merge conflicts where each side's intent is clear and kept. A fix that changes behaviour is never trivial, however small, and neither is anything you'd need to ask the author about. Make the change, run the checks or tests that cover it, and commit it with a message saying what and why. Don't push. Set `summary` to what you changed, and `reply` to one or two sentences for the review thread or comment saying what you did (empty for a failing check). Leave `report` empty.

**no_action**: nothing in this branch should change, and the author can't act on it either. For example, a check failing for a reason outside the code (an expired token, an outage in the CI or review service), a review comment the branch already addresses, or a comment on the PR that asks nothing of the branch (a CI summary, a merge-queue control, praise). Change nothing. Set `report` to why no action is needed, with the evidence, in two or three sentences. Leave `reply` empty.

**needs_person**: anything else. Change nothing, or put back what you changed. Write `report` for the person or agent who picks this up next: what is wrong, where, what you found out, and what you'd do.

The problem:
