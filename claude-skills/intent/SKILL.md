---
name: intent
description: Write or update an INTENT file from the discussion so far, in the user's own words - quotes chosen and ordered under the intent's headings, with every edit the agent makes shown in brackets or as an ellipsis, then checked against the session transcript by a script. Use when the user runs /intent, asks to "write the intent" or "capture the intent", or when post-process finds no intent for a change.
allowed-tools: Bash(python3 -I "${CLAUDE_SKILL_DIR}/check_quotes.py" *)
---

# Write the intent

An INTENT file is the user's intention for a feature: a non-exhaustive spec and
what is out of scope or deferred. The user works the design out in discussion;
this skill turns that discussion into an intent made of their words, so it
neither rewords them nor reads as notes.

## Where it goes

- `<project>/intents/UNIMPLEMENTED-INTENT-<topic>.md`, where `<project>` is the
  directory of the project the change is in (e.g. `projects/<name>/`), else the
  repo root. Rename it to `INTENT-<topic>.md` once the code meets it.
- If an intent for this topic exists, update that file: keep what is there, add
  what the discussion settled, and change a line only where the user changed
  their mind.

## The format

```
### <Title>

This intent is NON-EXHAUSTIVE.

Goal:

<quotes>

Context:

<quotes>

Requirements:

- <quote>
- (Defer) <quote>

Testing:

- <quote>

[] and … indicate claude edits
```

Leave out a section the user said nothing for. Don't fill it in.

## The words

Everything outside brackets is the user's, exactly, from their messages in
this session. Don't paraphrase it to fit; choose and order quotes instead.

- **Additions go in brackets**: a missing subject, a pronoun turned into its
  noun, a connecting word, `I [find]` for a typo. Correct typos, always in
  brackets.
- **Cuts are `…`**.
- **What the user agreed to but didn't say** (a proposal of yours they said yes
  to) goes in brackets whole, in your proposal's words, turned to their voice
  ("my", not "your").
- **Scope markers** `(Defer)`, `(Defer for now)` and `(Accept for now)` only
  where the user deferred or accepted something.
- No links, code fences or diagrams outside brackets unless the user wrote them.
- No brackets inside brackets: merge them into one.

What the user neither said nor agreed to stays out. List it in your reply as
open questions.

## Check it

Run, and fix every line it reports until it prints nothing:

```
python3 -I "${CLAUDE_SKILL_DIR}/check_quotes.py" <intent file> ${CLAUDE_SESSION_ID}
```

Outside Claude Code (e.g. Antigravity), pass the path to `check_quotes.py` alongside this `SKILL.md` and the current conversation ID.

It reports each piece outside brackets and `…` that the user didn't type. Never
make it pass by bracketing the user's own words.

## Hand over

Commit the intent on its own. Tell the user its path, the open questions, and
any line you changed in an existing intent.
