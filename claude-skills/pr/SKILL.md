---
name: pr
description: Title and describe a new pull request. Use before opening a PR, or when writing the title or description of one being opened.
---

## Title

Ask the user for the title with a suggestion. Use the user's title verbatim.

## Description

The user writes their own description above this section. Write only the
section below, and fill every line from the diff and the commits. Leave an
optional line out rather than writing "None".

```markdown
## Claude's Blog

_by <your session name>_ (only if you have one)

<The goal, in one sentence.> <Why we want it, in one sentence.>

**Start here:** [<path>:<line>](<diff link>), [<path>:<line>](<diff link>)

**Before:** <what a user or caller observes today, in one sentence>
**After:** <what they observe once this merges, in one sentence>

**Supporting changes** (optional)
- <change>: <why the behaviour needs it>

**Verified**
- <test, command or screenshot>: <what it showed>

**Not verified** (optional)
- <what the verification doesn't prove>

**Risk** (optional)
- Rollout: <order, pins, flags, migrations or rollback>
- Coverage removed: <tests dropped, and what covers their rules now>
- Unknowns: <assumptions not confirmed, such as a root cause>

**Out of scope:** <follow-ups this PR deliberately leaves out> (optional)
**Depends on:** #<number> (optional)
```

Rules for the content:

- Before and After describe behaviour someone can observe, not code
  structure. For a test or CI change, say what CI or a developer sees. For a
  refactor, say what becomes possible or simpler.
- **Start here** lists where a reviewer should begin reading, as paths from
  the repo root and line numbers, linked into the PR's diff. Give one
  entrypoint per slice of the change, a path through it that can be read on
  its own, in the order to read them. Most PRs have one. The link needs
  the PR number, so open the PR, then run
  `diff-link.py OWNER/REPO PR_NUMBER PATH LINE` (beside this file) and add the
  link with `gh pr edit --body-file`.
- **Supporting changes** are changes the behaviour needs but that aren't the
  behaviour itself, such as image pins, config or a refactor. If removing one
  would remove the behaviour, it belongs in Before and After instead.
- **Verified** lists only what was run and what it showed. Whatever that
  doesn't prove, such as a fix for a flake that was never reproduced, goes in
  **Not verified**.
- **Risk** uses only the sub-labels that apply.
- **Depends on** lists only PRs that must merge first. Never list later PRs:
  they don't exist when this one is written, and the line goes stale.
- Link the Google AIPs the change follows (https://google.aip.dev/<number>).
- Write in plain sentences. No headers inside the section, no emoji, no
  bold beyond the field labels.
