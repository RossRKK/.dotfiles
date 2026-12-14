---
name: triage
description: Read and set file decisions (approved, rejected or cleared) in triage.nvim's branch review, in the reviewer's running nvim. Use when asked to approve, reject, untriage or check the review status of files in a review, nitpick or triage.
---

# Read and set decisions in triage.nvim

triage.nvim (the branch review in nvim, beside nitpick's comments) keeps an
approved or rejected decision for each changed file. Only mark the files the
reviewer names. Don't decide on a file yourself.

## Connect

You need the reviewer's nvim, so `$NVIM` must be set. If it isn't, say so and
stop. Every call goes to that nvim:

```sh
nvim --server "$NVIM" --remote-expr "luaeval('<lua expression>', <argument>)"
```

The Lua gets `<argument>` as `_A`. Pass paths as arguments, never pasted into
the Lua.

Review mode must be on in the repo. This prints the base it diffs against, or
`v:null` when review mode is off:

```sh
root=$(git rev-parse --show-toplevel)
nvim --server "$NVIM" --remote-expr "luaeval('require(\"triage\").reviews[_A]', '$root')"
```

If review mode is off, ask the reviewer to turn it on (`<leader>rt`).

## Mark

Use absolute paths. Check a file's status first:

```sh
nvim --server "$NVIM" --remote-expr "luaeval('tostring(require(\"triage\").status(_A))', '$abs')"
```

| Status | Meaning |
| --- | --- |
| `changed` | Not reviewed yet. |
| `stale` | Approved, then edited again. |
| `approved` | Already approved. |
| `rejected` | Rejected. |
| `revised` | Rejected, then edited again. |
| `nil` | Not part of the review. |

Set the decision on a file, or on a directory and every changed file under it.
Use `"approved"` or `"rejected"` as the first argument, or `nil` to clear the
decision:

```sh
nvim --server "$NVIM" --remote-expr "luaeval('require(\"triage\").mark(\"approved\", _A)', '$abs')"
```

Don't overturn a decision the reviewer made (for example, approving a
`rejected` file) unless they ask you to.

`mark` finishes asynchronously, and marks that overlap lose each other's
decisions. Before marking the next file, wait until this file's status has
changed. To mark several files, mark the directory that holds them when it holds
nothing else.

Report what you marked and anything you left, with its status.
