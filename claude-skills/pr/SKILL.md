---
name: pr
description: Plan, title and describe pull requests so a human can review them. Use before opening or updating a PR, when writing or rewriting a PR title or description, or when planning how to split work into a stack of PRs.
---

# Reviewable pull requests

How to split work into PRs is in CLAUDE.md under "Pull requests". This skill
covers the title and the description.

## Title

A reviewer distrusts a title that reads as machine-written, so write it the way
the repo's people do.

1. Run `gh pr list --state merged --limit 30 --json title,author` and match the
   style of human-authored titles: prefixes, ticket keys, capitalisation.
2. Use the imperative mood ("Retry failed uploads"), about 50 characters, and
   say what behaviour changes, not which files moved.
3. Name one change. If the title needs "and" or a comma, the PR is two PRs.
4. Avoid these words and patterns, which mark a title as Claude's:
   "comprehensive", "robust", "enhance", "streamline", "improve" with no
   object, "various", em dashes, and restating the diff ("Add FooService class
   and tests").

## Description

The user writes their own description above this section. Write only the
section below, and fill every line from the diff and the commits. Leave an
optional line out rather than writing "None".

```markdown
## Claude's Blog

<The goal, in one sentence.> <Why we want it, in one sentence.>

**Start here:** <the file or commit to read first>. <Which commits are
mechanical and can be skimmed; where scrutiny is needed.>

**Before:** <what a user or caller observes today, in one sentence>
**After:** <what they observe once this merges, in one sentence>

**Testing:** <the tests, commands or screenshots that show it works>
**Out of scope:** <follow-ups this PR deliberately leaves out> (optional)
**Risk:** <migrations, flags, rollout or rollback> (optional)
**Depends on:** #<number> (optional)

<by-line with your session name, if you have one>
```

Rules for the content:

- Before and After describe behaviour someone can observe, not code
  structure. If there is no observable change (a refactor), say what becomes
  possible or simpler.
- **Start here** names a real path or commit hash, so the reviewer can jump
  to it.
- **Depends on** lists only PRs that must merge first. Never list later PRs:
  they don't exist when this one is written, and the line goes stale.
- Link the Google AIPs the change follows (https://google.aip.dev/<number>).
- Write in plain sentences. No headers inside the section, no emoji, no
  bold beyond the field labels.
