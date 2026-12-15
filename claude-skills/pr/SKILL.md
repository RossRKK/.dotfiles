---
name: pr
description: Title and describe a new pull request so a human can review it. Use before opening a PR, or when writing the title or description of one being opened.
---

# Reviewable pull requests

How to split work into PRs is in CLAUDE.md under "Pull requests". This skill
covers the title and the description.

## Title

A reviewer distrusts a title that reads as machine-written, so write it the way
the repo's people do.

1. Run `gh pr list --state merged --limit 30 --json title,author` and match the
   style of human-authored titles: prefixes, ticket keys, capitalisation.
   Where the user's own titles differ from the rest of the repo, follow the
   user's.
2. Use the imperative mood ("Retry failed uploads"), about 50 characters, and
   say what behaviour changes, not which files moved.
3. Avoid these words and patterns, which mark a title as Claude's:
   "comprehensive", "robust", "enhance", "streamline", "improve" with no
   object, "various", em dashes, and restating the diff ("Add FooService class
   and tests").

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

**Supporting changes:** <changes the behaviour needs that aren't the behaviour itself, such as image pins, config or a refactor, and why each is needed> (optional)
**Testing:** <the tests, commands or screenshots that show it works>
**Out of scope:** <follow-ups this PR deliberately leaves out> (optional)
**Risk:** <migrations, flags, rollout, rollback or coverage removed> (optional)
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
- **Depends on** lists only PRs that must merge first. Never list later PRs:
  they don't exist when this one is written, and the line goes stale.
- Link the Google AIPs the change follows (https://google.aip.dev/<number>).
- Write in plain sentences. No headers inside the section, no emoji, no
  bold beyond the field labels.
