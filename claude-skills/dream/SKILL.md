---
name: dream
description: Distil Ross's Claude Code conversations into the knowledge base at ~/knowledge-base, refresh stale Claude memories, and find instructions he keeps repeating that no CLAUDE.md or AGENTS.md captures yet. Use when asked to "dream", to update or backfill the knowledge base from conversations, or to mine past sessions for knowledge, memories or repeated instructions.
---

# Dream

Read every conversation the knowledge base has not taken in yet, and file what
was learned. Sonnet agents read each conversation and pull out what is worth
keeping, because most of a transcript is tool output and narration; more
Sonnet agents write the knowledge base from those extracts, one agent per area
so no two write the same files.

`~/knowledge-base/AGENTS.md` says where knowledge goes and how a note is
written. Read it first, and stop if the repository is missing.

Run the scripts with `python3 -I`. Work in the session scratchpad: `$S` below
is a new `dream-<date>` directory in it, with `digests/` and `extracts/`
directories made before step 1.

## 1. List and digest

```bash
python3 -I ~/.claude/skills/dream/scripts/transcripts.py list > $S/pending.jsonl
```

Each line is a conversation with new content: its `path`, `slug`
(`<start date>_<end date>_<session id prefix>`), `title`, `cwd`, `end`, and
`dreamed_until`, the point the knowledge base already holds it to. Digest each
one up to the `end` the ledger will record, passing `--after <dreamed_until>`
when it is set:

```bash
python3 -I ~/.claude/skills/dream/scripts/transcripts.py digest <path> --until <end> [--after <dreamed_until>] > $S/digests/<slug>.md
```

Tell Ross how many conversations and roughly how many tokens (digest bytes / 4)
are pending before going on. Past 20 conversations, run steps 2 and 3 as a
Workflow (invoking `/dream` is the opt-in): load the `workflow-authoring` skill
and put each step in its own phase.

## 2. Extract (Sonnet)

One `sonnet` agent per digest, in the background, with this prompt filled in:

> Read `<digest path>`, a Claude Code conversation between Ross (a software
> engineer at OxIonics, now IonQ) and Claude, started in `<cwd>`. Write
> `<extract path>` with exactly these three sections, leaving a section's body
> empty when it has nothing:
>
> `## Knowledge` — what someone working in this area later would want to know
> and could not get from the code: decisions and why, how a system really
> behaved, gotchas and their fixes, who owns or decided what, the state work
> was left in (PRs, branches, tickets by number). Put each fact under a
> `### <path>` heading naming where it belongs in the knowledge base, following
> the layout in `~/knowledge-base/AGENTS.md` (for example
> `### ionics/projects/honcho`, `### ionics/systems/tinycastle`,
> `### dotfiles`, `### work`). Give absolute dates. Skip narration of what was
> tried, and anything the conversation shows was later found wrong.
>
> `## Instructions` — every time Ross told Claude how to work: corrections,
> pushback on a kind of change, stated preferences. Quote him closely, say
> whether it applied everywhere, to one repo or to one project, and what Claude
> had done to prompt it.
>
> `## Memory` — anything said that shows a Claude memory or instruction (the
> ones loaded into the conversation) is out of date or wrong, with what is true
> now.
>
> Write nothing else: no preamble, no summary of the conversation.

## 3. Write the knowledge base (Sonnet)

```bash
python3 -I ~/.claude/skills/dream/scripts/transcripts.py group $S/extracts $S/grouped
```

This leaves one file per area (`ionics__projects__honcho.md`, `dotfiles.md`,
…) with that area's knowledge from every conversation, oldest first,
`_instructions-and-memory.md`, and `_writers.json`: for each area its `input`
file, the knowledge-base directory it `owns`, and the nested directories it
must `leave_alone` because another writer owns them. Read `_writers.json`
yourself and pass each writer its entry.

Start one `sonnet` agent per entry. Each one reads
`~/knowledge-base/AGENTS.md`, the existing notes in its directory, and its
input, then writes notes and indices in its directory, outside the ones it
leaves alone: merge new knowledge into existing notes, let later knowledge
replace earlier, and drop what the code or the real repo's `AGENTS.md` already
says. Every directory it creates gets a `CLAUDE.md` holding only `@AGENTS.md`
and an `AGENTS.md` index. It runs no git commands that change the repository
and does not touch indices above its directory.

At the same time start one `sonnet` curator agent on
`_instructions-and-memory.md`. It reads every memory file under
`~/.claude/projects/*/memory/`, `~/.claude/CLAUDE.md` and the `AGENTS.md` or
`CLAUDE.md` files of the repositories the instructions were about, then:

- rewrites or deletes memories the conversations show are stale, keeping each
  `MEMORY.md` index in step;
- returns, without editing any `CLAUDE.md` or `AGENTS.md`, each instruction Ross
  gave in two or more conversations that nothing loaded captures, with where it
  belongs and the conversations that show it. It leaves out what agents already
  do by default or a skill already tells them to: on 2026-12-18 Ross turned
  down "tours start with plain-language background" for that reason.

## 4. Commit

When every writer has finished, add each new area to its parent's index, then
commit each area separately on `main` with a message saying what was learned.
Finish with an empty commit recording every conversation in `pending.jsonl`,
with or without knowledge, so the next run skips it:

```bash
python3 -I ~/.claude/skills/dream/scripts/transcripts.py ledger $S/pending.jsonl --subject "Dream <date>: <n> conversations" \
    | git -C ~/knowledge-base commit --allow-empty -F -
```

Report to Ross: the areas written, the memories changed, and the proposed
instructions for him to accept before you add any of them.
