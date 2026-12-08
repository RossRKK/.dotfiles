---
name: post-process
description: Post-process a finished change with reviewers who never saw it being written - a code review for bugs and quality, mutation testing of its tests, a cheap model guessing what every new name means (misread names get renamed), and a comment review. Use once a change's implementation and design are complete and committed, before opening or updating its PR, or when asked to "post-process", "polish" or "clean up" a change.
---

# Post-process a change

The implementing agent knows what every name and comment means, so it can't
judge whether they're clear, and it wrote the tests it would be checking. Each
step here is done by a fresh sub-agent that only gets the diff and the step's
brief.

## Pin the change

- The change is `<base>..HEAD`. `<base>` is what the user names, else the PR's
  base (`gh pr view --json baseRefName`), else `git merge-base HEAD
  origin/<default branch>`. Use the SHA, not a branch name.
- Everything must be committed and the test suite green before starting. A red
  baseline makes the mutation step meaningless: stop and say so.

## Run the steps

Run them one at a time, in this order, each to completion: they edit the same
files. Each step commits its own changes.

| Step | Agent | Brief |
|---|---|---|
| 1. Code review | `general-purpose` | `steps/review.md` |
| 2. Mutation testing | `general-purpose` | `steps/mutation.md` |
| 3a. Guess the names | `general-purpose`, `model: "haiku"` | `steps/name-guess.md` |
| 3b. Rename the misread | `general-purpose` | `steps/rename.md` + 3a's report |
| 4. Comment review | `general-purpose` | `steps/comments.md` |

The review goes first because its fixes change the code the rest check; tests
come next so the names and comments they add get reviewed too; comments come
last so they describe the final names.

The prompt for each agent is exactly:

```
Read <absolute path to this skill>/steps/<step>.md and follow it.
The change under review is <base sha>..HEAD in <repo path>.
```

Step 3b's prompt also carries 3a's report verbatim. Add nothing else: no
summary of the change, what it's for, or how it works. That context is what the
reviewers must not have. Never use a `fork` agent for a step.

## Report

When all steps are done, list each step's commits and anything a step flagged
but didn't change (review findings left for the author, surviving mutants, names it kept and why).
