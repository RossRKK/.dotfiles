---
name: post-process
description: Post-process a finished change with reviewers who never saw it being written - a check that it meets its INTENT file (writing one from the discussion first if there is none), a code review for bugs and quality, a cheap model saying what every new name and comment means, a comment review, and mutation testing when asked - then apply what they find, renaming every misread name and rewriting every misread comment. Use once a change's implementation and design are complete and committed, before opening or updating its PR, or when asked to "post-process", "polish" or "clean up" a change.
---

# Post-process a change

The implementing agent knows what every name and comment means, so it can't
judge whether they're clear, and it wrote the tests it would be checking. Fresh
sub-agents that only get the diff review the change and report; you apply what
they find.

## Find the intent

The intent is the `UNIMPLEMENTED-INTENT-<topic>.md` or `INTENT-<topic>.md` in an
`intents/` directory that the change adds, edits, or is about. If there is
none and this session discussed the design, write one with the `intent` skill
and commit it, so the change includes it. If there is none and no discussion to
quote, go on without one and say so in the report.

## Pin the change

- The change is `<base>..HEAD`. `<base>` is what the user names, else the PR's
  base (`gh pr view --json baseRefName`), else `git merge-base HEAD
  origin/<default branch>`. Use the SHA, not a branch name.
- Everything must be committed and the test suite green before starting. A red
  baseline makes the review and mutation testing meaningless: stop and say so.

## Send the reviewers

Start them in one message so they run in parallel. None of them edits the
change; each reports back. Each is its own agent type, so pass it as
`subagent_type` with no `model` or `isolation`: the type sets those.

- `post-process-review`: bugs and code quality.
- `post-process-reader`: says what each new name and comment means.
- `post-process-comments`: the comment rule.
- `post-process-intent`: whether the change meets its intent, when there is
  one.
- `post-process-mutation`: only when the user asks for mutation testing. It
  takes much longer and runs the suite many times.

The prompt for each agent is exactly:

```
The change under review is <base sha>..HEAD in <repo path>.
```

For `post-process-intent`, add a second line, `The intent is <path>.` Add
nothing else: no summary of the change, what it's for, or how it works.
That context is what the reviewers must not have. Never use a `fork` agent.

## Apply the findings

Act on every finding, or record why not for the report. Knowing what the code
means is not a reason to dismiss one: that's the bias the reviewers are there
to catch. Commit each kind of change on its own, in this order, running the
full suite before each commit:

1. **Review fixes**, one commit per fix, saying what was wrong, including each
   requirement the intent reviewer found unmet. Findings that need the user's
   intent to settle go to the report unfixed.
2. **Tests** that kill each surviving mutant, when mutation testing ran. Confirm
   each new test fails with the mutant applied (in a scratch `git worktree`,
   never the working tree) and passes at HEAD.
3. **Renames.** Rename every name the reader got wrong, marked `don't know`,
   or marked `unsure` with a vague guess; no exceptions for names you find
   clear. The new name says what it's for, not its type or jargon, in the
   repo's conventions. Rename every use with the language server or a
   refactoring tool. Names in a published API, wire format or stored schema go
   to the report instead. One mechanical commit listing old → new.
4. **Comment fixes** from the comments reviewer, and a rewrite of every
   comment the reader misread by the same test as names.
5. **The intent's rename.** Once every requirement is met or deferred, `git mv`
   the intent from `UNIMPLEMENTED-INTENT-` to `INTENT-` in a commit of its own.
   An unmet or unclear requirement blocks it and goes to the report. Never edit
   the intent to match the code: report where it is out of date.

## Report

List each commit, then everything left undone: review findings for the user,
unmet or unclear requirements of the intent and where it is out of date,
mutants left alive, names and comments kept, each with why.
