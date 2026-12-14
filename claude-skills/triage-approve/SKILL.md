---
name: triage-approve
description: Mark files approved in triage.nvim's branch review, in the reviewer's running nvim. Use when asked to approve files in a review, nitpick or triage.
---

# Approve files in triage.nvim

triage.nvim (the branch review in nvim, beside nitpick's comments) keeps an
approved or rejected decision for each changed file. You only mark the files
the reviewer names. Don't pick files to approve yourself.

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
| `rejected`, `revised` | The reviewer rejected it. Leave it unless they say otherwise. |
| `nil` | Not part of the review. |

Approve a file, or a directory and every changed file under it:

```sh
nvim --server "$NVIM" --remote-expr "luaeval('require(\"triage\").mark(\"approved\", _A)', '$abs')"
```

`mark` finishes asynchronously, and marks that overlap lose each other's
decisions. Before marking the next file, wait until this file's status reads
`approved`. To approve several files, mark the directory that holds them when
it holds nothing else.

Report what you approved and anything you left, with its status.
