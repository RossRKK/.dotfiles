# Cheatsheet

## Contents

- [Editing](#editing) — modes · movement · editing · surround · text objects · search · splits & buffers
- [Workspaces](#workspaces) — one project per tab · `Space+t`
- [Navigation](#navigation) — `g` go-to · `]`/`[` next/prev · Flash jumps
- [Find and lists](#find-and-lists) — `Space+f` find · `Space+l` Trouble
- [Code and diagnostics](#code-and-diagnostics) — `Space+c` action · `Space+rn` rename · `Space+d` diagnostics · `Space+u` undo · `:Videre`
- [Tests and debugging](#tests-and-debugging) — `Space+T` neotest · dap debug
- [Git](#git) — `Space+g` hunks · merge conflicts
- [Branch review](#branch-review) — review mode · inbox · outbox · PR comments
- [File explorer](#file-explorer) — neo-tree keys · git glyphs · review indicators
- [Terminal](#terminal) — side terminal · tabs
- [Fish](#fish) — fzf.fish pickers · autopair
- [tmux](#tmux)
- [dotfiles](#dotfiles)

---

## Editing

### Modes

| Key       | Action                 |
| --------- | ---------------------- |
| `i`       | Insert before cursor   |
| `a`       | Insert after cursor    |
| `o` / `O` | New line below / above |
| `]<Space>` / `[<Space>` | Blank line below / above (stays in normal mode; takes a count) |
| `v`       | Visual mode            |
| `V`       | Visual line mode       |
| `Ctrl+Q`  | Visual block mode      |

### Movement

| Key                 | Action                     |
| ------------------- | -------------------------- |
| `h j k l`           | Left / down / up / right   |
| `w` / `b`           | Next / prev word           |
| `0` / `$`           | Start / end of line        |
| `gg` / `G`          | Top / bottom of file       |
| `Ctrl+U` / `Ctrl+D` | Scroll half page up / down |
| `Ctrl+O` / `Ctrl+I` | Jump back / forward        |

Hardtime hints on the 4th quick repeat of `hjkl` (arrows are off entirely) with a
better motion (`5j`, `Ctrl+D`, `w`/`f`, flash's `s`) but lets the key through.
`:Hardtime report` lists the habits it has seen most; `Space+up` toggles it off
and on (arrows come back while off). Inactive in the terminal. The mouse is on
by default; `Space+um` toggles it.

### Editing

| Key               | Action                                 |
| ----------------- | -------------------------------------- |
| `ciw`             | Change word                            |
| `ci(` `ci"` `ci{` | Change inside parens / quotes / braces |
| `dd` / `yy`       | Delete / yank (copy) line              |
| `p` / `P`         | Paste below / above                    |
| `u` / `Ctrl+R`    | Undo / redo                            |
| `Ctrl+S`          | Save                                   |
| `Ctrl+V`          | Paste clipboard (Neovide only; insert/cmdline/terminal). In a terminal, an image goes to the program inside -- so screenshots paste into Claude Code |
| `Space+R`         | Reload file from disk                  |
| `Space+N`         | Toggle relative line numbers (absolute is the default) |
| `Space+s`         | Toggle spell check (see Spelling below)  |
| `.`               | Repeat last change                     |

Delete/change (`d D c C x X`) never write the clipboard — only yanks do. To
actually cut, name a register: `"ad` cuts to register a. (Clipboard is special:
with `clipboard=unnamedplus`, `"+d` can't be told apart from a plain delete, so
it also blackholes — yank to reach the clipboard, or use `"*` for the primary
selection.) Exception: `p` over a visual selection still yanks the replaced
text (the swap trick).

### Spelling

On by default in prose filetypes (markdown, text, gitcommit, rst, tex, typst),
using `en_gb` — so US spellings get flagged too, keeping a document consistent.

| Key             | Action                                                    |
| --------------- | --------------------------------------------------------- |
| `]s` / `[s`     | Next / previous misspelling                               |
| `z=`            | Suggestions for the word under the cursor (a snacks picker) |
| `1z=`           | Apply the first suggestion outright, no picker            |
| `zg` / `zw`     | Add the word to the wordlist / mark it wrong              |
| `zug` / `zuw`   | Undo a `zg` / `zw`                                        |
| `Space+s`       | Toggle spell check for the current window                 |

The writing loop is `]s` to jump, then `1z=` for an obvious typo or `z=` to
pick. `.` repeats the last `z=`, which fixes a typo you made consistently.

`zg` writes to `~/.local/share/nvim/site/spell/en.utf-8.add`, outside this
repo — added words aren't tracked in git.

### Surround (nvim-surround)

| Key             | Action                                        |
| --------------- | --------------------------------------------- |
| `ysiw"`         | Wrap word in quotes                           |
| `ysiw)` `ysiw}` | Wrap word in parens / braces (no inner space) |
| `ysiw(` `ysiw{` | Wrap word in parens / braces (inner space)    |
| `yss)`          | Wrap whole line in parens                     |
| `S)` (visual)   | Wrap selection in parens                      |
| `cs"'`          | Change surrounding `"` to `'`                 |
| `ds"`           | Delete surrounding quotes                     |

### Text objects & motions (treesitter)

Syntax-aware, so these mean the same thing in every language with a parser.
Combine with any operator: `dif` deletes a function body, `yac` yanks a class,
`cia` changes an argument.

| Key             | Action                                          |
| --------------- | ----------------------------------------------- |
| `af` / `if`     | A function / just its body                      |
| `ac` / `ic`     | A class / just its body                         |
| `aa` / `ia`     | An argument (with comma) / just the argument    |
| `ai` / `ii`     | Current indent scope (snacks, not treesitter)   |
| `]m` / `[m`     | Next / prev function start                      |
| `]M` / `[M`     | Next / prev function end                        |
| `Space+a`       | Swap argument with the next one                 |
| `Space+A`       | Swap argument with the previous one             |

The cursor doesn't have to be inside the text object — `dif` from the blank
line above a function still takes that function. The swaps are dot-repeatable,
so `Space+a` then `.` walks an argument along the list.

### Search

| Key       | Action                 |
| --------- | ---------------------- |
| `/`       | Search forward         |
| `n` / `N` | Next / prev match      |
| `Esc`     | Clear search highlight |

### Cmdline (noice)

`:`, `/` and `?` open in a popup in the middle of the screen. Completions show
as you type.

| Key                                  | Action                            |
| ------------------------------------ | --------------------------------- |
| `Tab` / `S-Tab`, `Ctrl+N` / `Ctrl+P` | Next / prev completion            |
| `Up` / `Down`                        | History, filtered by what's typed |
| `Ctrl+F` / `q:`                      | Edit history in a window          |

### Splits & Buffers

| Key                   | Action                                      |
| --------------------- | ------------------------------------------- |
| `Ctrl+W v` / `:vsp`   | Vertical split                              |
| `Ctrl+W s` / `:sp`    | Horizontal split                            |
| `Ctrl+W q`            | Close this split                            |
| `Ctrl+W o`            | Close all other splits                      |
| `Ctrl+H/L/J/K`        | Move between splits (works in terminal too) |
| `Ctrl+W H/J/K/L`      | Move this split to the far left/bottom/top/right |
| `Ctrl+W x`            | Swap with the next split                    |
| `Ctrl+W =`            | Equalise split sizes                        |
| `Ctrl+W _` / `Ctrl+W \|` | Maximise height / width                  |
| `:vert res 80`        | Resize vertical split to 80 columns         |
| `Shift+L` / `Shift+H` | Next / prev buffer (within this workspace)  |
| `Space+h`             | Go to the workspace overview (leftmost tab) |
| `Space+x`             | Close buffer                                |
| `Space+X`             | Close all buffers in this workspace         |
| `Space+.`             | Toggle scratch buffer (per project)         |
| `Space+S`             | Pick among all scratch buffers              |

The **greeter** is the leftmost buffer tab, labelled `Overview` — one per
workspace, always there, so going back to it is `Space+h` or `<S-h>`
off the left end. It's also what the main window falls back to when the last
buffer closes, rather than a blank `[No Name]`. `Space+X` is the quick way back
to it. It's a stack of windows, top to bottom:

1. **PR** — only when the branch has a PR: the PR itself as nitpick's PR
   buffer, taking the room. It opens on the PR's stack (a PR on its own is a
   stack of one): each open PR chained to it through its base branch, top
   first, its number, title, review decision and checks, the current one
   marked `◉`, over the branch the bottom one merges into. `Enter` on another
   row switches to the workspace tab whose worktree has its branch, else runs
   `gh pr checkout` in this worktree; `gx` opens it in the browser. The stack
   fills in a few seconds after the PR, once GitHub has been walked. Under it:
   state, then `Size:` when the branch changes something (the branch's diff to
   its review base, `+adds -dels`, a bar and a legend by review tier, as in the
   inbox; binary files count no lines), author, reviewers as GitHub's Reviewers panel lists them (a shield
   `` marks a CODEOWNERS request; `●` pending, `` commented, `✓`
   approved, `✗` changes requested; `for org/team` names the team a review was
   for), merge state and checks, each failed or running check its own row
   that `gd` opens. Edit the title (the current stack row) or the description
   (below the rule) in place and `:w` or `Ctrl+S` saves them to GitHub; it
   refuses if GitHub's copy changed since it loaded. Under the description,
   the conversation, newest activity first: comments on the PR, reviews'
   summaries and threads on the code (file:line, then the end of the diff).
   Each thread is a fold (`za` toggles it): resolved ones start closed, the
   rest open, and a reload keeps them as you left them. Bot-only threads are
   hidden and counted. Your own comments edit in place too, saved by the same `:w`.
   `Space+ra` on a thread replies (in it for one on the code, else a comment to
   its author), `Space+rc` comments on the PR, both in the compose box. It
   refreshes itself when the branch or HEAD moves, unless it holds unsaved
   edits. `:NitpickPr [n]` opens any PR the same way.
2. **Inbox** — the [inbox](#inbox-spacerq) and
   [outbox](#outbox-spacerm) counts, held to their height. It doesn't depend on
   the branch.

   Without a PR, in a repo, this is the whole queue instead, taking the room
   from the start (it says so while it fetches, or why it couldn't), rendered as markdown: a `#` heading
   per list with its counts by tier, a `##` per tier, then each PR as a `###`
   (number and title), its author and why it's there, and its `+adds -dels`
   (generated files left out; the PR's header has the breakdown by tier). Your team's PRs are only
   counted, so what's on you stays near the top (`Space+rq` lists them).
   `Enter` on any of a PR's lines opens it as the pickers do (a worktree tab,
   in review mode), `gx` opens it in the browser, and `Alt+c`/`Alt+x` mark a
   inbox PR replied or mute it. It redraws as the queue refreshes.
3. **Todo list** — `~/todo.md`, the real file, so edit it there. It keeps a
   third of the room under the PR or the queue, and fills everything below the
   counts otherwise.

Outside a git repo the greeter is just the counts and the todo list. The windows around the counts close as soon as anything takes the
greeter's place: a file, a terminal, an agent chat (`Ctrl+B Z`), any buffer.
Floats don't count. They come back whenever the greeter is shown again, and
showing it never adds a second set.

### Todo list (checkmate)

`~/todo.md` opens with [checkmate](https://github.com/bngarren/checkmate.nvim):
checkboxes render as `□` / `✔` and stay plain `- [ ]` / `- [x]` on disk. These
keys exist only in todo files, where they take over neotest's `Space+T`.

| Key                     | Action                                       |
| ----------------------- | -------------------------------------------- |
| `Space+TT`              | Toggle the todo split below the main window (any buffer, any tab) |
| `Space+Tt`              | Toggle the item (or a visual selection)      |
| `Space+Tc` / `Space+Tu` | Check / uncheck                              |
| `Space+Tn`              | New item                                     |
| `Space+Tr`              | Turn the item back into plain text           |
| `Space+Ta`              | Archive done items to a section at the end   |
| `Space+TF`              | Pick an item from this file                  |
| `Space+T=` / `Space+T-` | Cycle to the next / previous state           |
| `Space+Tp` `Ts` `Td`    | Add a @priority / @started / @done tag       |
| `Space+Tv`              | Change the value of the tag under the cursor |
| `Space+T]` / `Space+T[` | Next / previous tag                          |
| `Enter` / `Shift+Enter` | (insert) Next item / indented next item      |

### Layout

The IDE layout: the explorer on the **left**, the side terminal on the
**right**, the editor in the middle. [edgy](https://github.com/folke/edgy.nvim)
pins the explorer; the side terminal's column is fishmonger's own, with
everything stacked in it (an agent chat and its prompt, panes, the task and
referenced-files lists). Each side opens at its opening size (the side panel
at 40% of the screen, following screen resizes) and keeps whatever you resize
it to, by `Ctrl+w`, a drag or the arrow keys below, until `Space+wr`. Keys work
in normal mode while focused inside the explorer or the side panel:

| Key                     | Action                                  |
| ----------------------- | --------------------------------------- |
| `Ctrl+Right` / `Ctrl+Left` | Grow / shrink the edge's width       |
| `Ctrl+Up` / `Ctrl+Down`    | Grow / shrink the height of the window you are in |
| `Space+wr`                 | Reset both edges to opening sizes    |
| `]w` / `[w`                | Explorer: next / prev window in the edgebar |
| `Q`                        | Explorer: close the whole edgebar    |

Because edgy follows resizes now, neo-tree's `e` (auto-expand-width, fit the
longest name) works again — it no longer fights the panel width. `Space+wr`
switches auto-expand back off as it resets.

Notifications and messages are toasts (top-right): noice routes them through
the snacks notifier. `Space+n` opens the scrollback history of everything that
was notified; `:Noice` opens noice's message history. A message too long for a
toast opens in a split.

---

## Workspaces

A **workspace** is one project in one nvim tabpage: its own explorer rooted at
that project, its own side terminals, its own cwd. Opening a second project is
`Space+tn` rather than a second nvim. Each workspace has a **number**, shown at
the front of its tab label, and `Alt+N` jumps to it from any mode — including
from inside the terminal. The numbers are stable like terminal slots: a new
workspace takes the lowest free number, and closing one leaves a gap instead of
renumbering the rest.

| Key         | Action                                                     |
| ----------- | ---------------------------------------------------------- |
| `Space+tn`  | New project tab — names one from zoxide's list             |
| `Alt+1-9`   | Switch to workspace N (works in terminal mode too); an unused number opens the project picker, and the pick becomes workspace N |
| `Space+tt`  | Switch to an open project (picker; matches number or name) |
| `Space+tx`  | Close this project tab (its terminals and agents shut down with it, without asking) |
| `Space+tX`  | Close this worktree tab and remove its worktree, keeping the branch (asks first if it has uncommitted or untracked files or unsaved buffers, only then `--force`; its agents end without asking) |
| `gt` / `gT` | Next / prev tab                                            |

`Alt+B` is the workspace prefix: the same keys as the terminal's `Ctrl+B`, with
Alt instead of Ctrl. It works from the terminal too (there it takes fish's
`Alt+B` back-a-word; `Ctrl+Left` still does that). Pressing one prefix then the
other (`Ctrl+B Alt+B`, or the reverse) cancels the first, and the second waits
for its key.

| Key           | Action                                                      |
| ------------- | ----------------------------------------------------------- |
| `Alt+B 1-9`   | Switch to workspace N, or open one into N (same as `Alt+N`) |
| `Alt+B c`     | Open a new workspace (project picker, lowest free number)   |
| `Alt+B &`     | Close this workspace (its agents end without asking) |
| `Alt+B . N`   | Renumber this workspace to N (`.` then `1-9`); swaps if N is taken |
| `Alt+B w`     | Open a new workspace — a worktree of a branch here, found by branch or by the agent whose worktree has it (lowest free number) |
| `Alt+B b`     | Open a new workspace — name a new branch, get its worktree (lowest free number) |
| `Alt+B e`     | Open a new workspace — browse the filesystem for one (float, lowest free number) |

Tab labels sit at the **right end of the bufferline**, showing the project name —
prefixed with the agent status icon of each of that project's Claude Code
terminals (the same coloured icons the agent view uses), so a
background workspace waiting on you says so — in that state's colour — without
switching to it. When the labels would crowd the current buffer off the bar,
every tab drops its repo name, then its branch, keeping the agent (a checkout
without one keeps its repo). The agent is the name terminal
1's Claude session goes by (`widget · calm-otter · main`), else an agent
worktree's directory name until its Claude is up. A session in its standing
role from `~/.config/claude-roles` is the whole label (`dotty`). (The
OS window title still tracks the workspace you're _in_.)

In an agent chat, a PR number (`#123`, or the number in a `…/pull/123` URL) is drawn as its banner, white on the colour that PR has in the inbox and its PR buffer. On github.com, nitpick's Tampermonkey script (`userscript/nitpick-pr-colour.user.js`) draws them as bold pills in the same colours, each a link to its PR.

Opening a workspace starts **an agent chat in terminal 1**, continuing that
directory's newest conversation (as `claude --continue` would), or a new one if
there is none. Once a session starts, the `claude-plugins/session-identity`
mod gives it a **name** derived from its id (`/rename`, e.g. `calm-otter`) and
the `/color` fewest live sessions are using. A resumed session keeps its name
and gets back the colour it last had, unless another live session holds it; a
fork gets a fresh name of its own. `/clear` starts a new session that keeps the
name, so a worktree's session is always addressed the same way, and gets a
colour other than the one it had. The name is what
other sessions address it by (`ListAgents` / `SendMessage`), and fishmonger draws
that terminal's tab and agent-view row in the same colour as its prompt bar.

Terminal 1's Claude, chat or TUI, runs with `WORKSPACE_TERMINAL=1`, and in the checkouts
listed in `~/.config/claude-roles` (`<checkout> <role>` per line, kept out of
this repo) it gets a fixed name, over any it was resumed or cleared with: in
`~/.dotfiles` it is **dotty**. Everywhere
else, worktrees included, it keeps its pet name.

Agents run `worktree-tab <branch>` instead of making worktrees themselves: it
opens the branch as a tab here (resolved as `Alt+B w` resolves it) in the
background, leaving you on your tab, and prints the name of the Claude that
starts there once it can take messages, so the agent knows who to hand the work
to.

Buffers are global in Vim, but the bufferline shows only those under the current
tab's project, and `Shift+L`/`Shift+H` cycle that filtered list.

The two openers are the fast path and the fallback. `Space+tn` ranks by
**frecency** — the same zoxide database `z` uses in the shell — so a couple of
letters of somewhere you work often lands it, but a directory you've never `cd`'d
into isn't in there at all. `Alt+B e` browses instead — a file tree in a float
over the editor, rooted at `~`: `l` / `h` / `Backspace` to move around (or
`Space` to expand a folder, as in the explorer), typing filters live, and `Enter`
opens the highlighted directory as a workspace. That's
the one for a fresh clone.

`Alt+B w` is the third opener, and the only one that can open a project that
doesn't exist yet: it lists the branches of the repo you're in (local and
remote), and `Enter` opens that branch's **git worktree** as a new tab — creating
the worktree under `<repo>/.worktrees/<branch>` if there isn't one. Type (or
paste, straight from GitHub) a name nothing matches and `Enter` first looks for
it on the remotes — fetching `origin/<name>` if it isn't known yet — and only
makes a new branch off `HEAD` when no remote has it. Picking a branch that
already has a worktree just opens it. A branch checked out in a worktree not named
after it (an agent's `.worktrees/<pet-name>`) shows that name in the agent's
colour, as on its fishmonger tab (dimmed when no colour is known), and typing
the agent's name finds it. A worktree on a detached HEAD gets a row too, by its
short sha, and picking it opens that worktree as it is.

The same thing is reachable from **lazygit**: `w` on a branch (local or remote)
opens it as a worktree project tab in the surrounding nvim.

**`AGENT_WORKTREES=1 nvim`** (experimental) makes worktrees per agent instead
of per branch: a branch checked out somewhere opens that worktree; any other
gets a new `.worktrees/<pet-name>`, and terminal 1's Claude in any worktree,
however opened, takes its directory's name (`CLAUDE_AGENT_NAME`) unless its
conversation already has one; the agent switches branches there, so a PR stack is one
checkout. Tabs read
`<repo> · <pet> · <branch>`. Neovide runs in this mode: on Linux its package is wrapped
with the flag (profiles/desktop.nix); on Windows (WSL) `hms` writes its
`%APPDATA%\neovide\config.toml` (shared config plus `neovim-bin = "env AGENT_WORKTREES=1 nvim"`,
profiles/windows-neovide.nix). Its fonts are installed by hand once (right-click, "Install for me"):
`0xProtoNerdFontMono-Regular.ttf`, `0xProtoNerdFontMono-Bold.ttf` (no Italic, so italics are slanted),
`DejaVuSansMono.ttf`, `DejaVuSansMono-Bold.ttf` and `NotoSansSymbols2-Regular.otf`.
On aether, `neovide-prometheus [file...]` opens Neovide on nvim running on
prometheus over SSH (`.local/bin/nvim-ssh`); closing the window ends that nvim.

So a branch becomes a project tab: its own checkout, terminals and buffer list,
with your main checkout untouched in the tab next door — no stash, no
`git checkout` dance, and an agent can work a branch while you work another.
`.worktrees/` is in the global gitignore, so it never shows up in `git status`.
To tidy up one you're in, `Space+tX` closes its tab and removes it. For the
lot, `git worktree-clean` lists the worktrees
whose HEAD is on a remote and that have no local changes (not even untracked
files); `-f` removes them, keeping their branches. It is a dry run without
`-f` and never touches the main or current checkout. A squash-merged branch
whose remote branch is gone is not "on the remote", so it survives: remove that
one with plain `git worktree remove`.

Separately, `gw` in the **docked explorer** opens the node's directory as its own
workspace tab — how a subdirectory of the current project, or a sibling repo you
were looking at, becomes a workspace of its own.

`nvim <dir>` still builds the first workspace exactly as before; the picker just
builds subsequent ones the same way.

Every opener — the pickers, `gw`, lazygit's `w`, and `nvim <dir>` from a side
terminal — **switches to the tab** if that exact directory is already open as a
workspace, rather than opening a duplicate. A subdirectory of an open project
still gets its own tab.

**Resuming workspaces after a restart.** nvim keeps the last session's
workspaces in `~/.local/state/nvim/workspaces.json`: each project's directory,
its number and terminal 1's Claude session. The first workspace an nvim opens,
however it is opened, starts a new session there: the file then holds only this
nvim's workspaces, so a run you chose not to resume is never mixed into the next
Resume. A second nvim running alongside (Neovide and terminal) takes the file
over the same way; the last one to change its tabs is the session saved. A
project leaves it when you close its tab (`Space+tx`, `Space+tX`); quitting
nvim, a crash or a WSL shutdown keep them all. An nvim that never opens a
workspace (nested, text mode) leaves the file alone.
On the start screen of a bare `nvim`, **`s` Resume** (or `:WorkspaceRestore`
from anywhere, even after opening something else first) reopens every project of
the session before this nvim's that isn't already open here, under its old
number where that is free, and terminal 1's agent chat loads its Claude session,
history and all, in the directory the session started in, even one that ran in
the Claude TUI. Its name and colour come back
with it. A session whose transcript is gone falls back to the directory's newest
conversation, and a project whose
directory is gone (a removed worktree) is skipped. Nothing resumes
on its own, so a second or nested nvim never starts duplicate agents. Only
terminal 1 comes back: other terminals' jobs and the open files don't.

---

## Navigation

### g — Go somewhere

| Key  | Action                                   |
| ---- | ---------------------------------------- |
| `gd` | Go to definition. On a PR number (`#123`, `owner/repo#123`, a PR URL's number) opens it as nitpick's PR buffer in the main window, a bare number in the workspace's repo. On a markdown link (files and agent chats) to a URL, opens it in the browser; a relative link to any file opens it (at the line of a GitHub `#L12`), from the file's directory or an agent chat's cwd; a `#heading` goes there |
| `gx` | On a PR number, opens the PR in the browser (a bare number in the workspace's repo); anywhere else, the builtin: the URL or path under the cursor |
| `gi` | Go to implementation                     |
| `gr` | Go to references                         |
| `gf` / `gF` | The builtins (nvim's own parsing, via `Ctrl-W f` / `Ctrl-W F`), opened in the **main window**. `gF` also jumps to the line (`foo.rs:42`, `foo.rs (42)`, …). Works from the terminal (enter terminal-normal mode with `Ctrl+N` first): jump to a path a program printed |
| `Space+o` | Open the path in a register in the main window (`"a Space+o` for register a; bare = clipboard) |
| `Space+yf` | Yank the open **file's** path (jumps back via `gf` / `Space+o`) |
| `Space+yl` | Yank the open file's `path:line` at cursor |
| `Space+ya` | Type `path:line` (visual: `path:a-b`) into the side terminal, unsubmitted — comment to the agent; from a chat or other fileless buffer, the line (visual: the selection) as a `>` quote |
| `K`  | Hover docs                               |

The file-path yanks (`Space+yf` / `Space+yl`) and `Space+o` are register-aware:
prefix `"a` to target register a — e.g. `"a Space+yf` yanks a path into register
a, then `"a Space+o` opens it. Bare (no prefix) uses the clipboard.

To yank a path out of *buffer text* (a path printed in the terminal, a diff, a
log) just use a native text object: `yiW` for a bare token, `yi(` for one
wrapped like `Read(src/foo.rs)`.

### ] / [ — Next / prev

| Key         | Action                 |
| ----------- | ---------------------- |
| `]d` / `[d` | Next / prev diagnostic |
| `]h` / `[h` | Next / prev git hunk   |
| `]i` / `[i` | Jump to bottom / top edge of the current scope (snacks) |

`]i` / `[i` shadow the builtins that echo the first line containing the keyword
under the cursor — an accepted trade-off. The scope also gives text objects:
`ii` / `ai` (operator/visual) select the current indent/treesitter scope.

### Flash — jump anywhere

| Key           | Action                                        |
| ------------- | --------------------------------------------- |
| `s{chars}`    | Jump to any visible match (labels appear; press the label) |
| `S`           | Select by treesitter node (expand with repeats) |
| `r` (op-pend) | "Remote" — e.g. `yr{jump}` yanks elsewhere without moving |

`s` shadows Vim's substitute — use `cl` (char) / `cc` (line) for that.

---

## Find and lists

### Space+f — Find

| Key        | Action                   |
| ---------- | ------------------------ |
| `Ctrl+P`   | Find files               |
| `Space+fg` | Live grep across project |
| `Space+fd` | Live grep in the current file's directory |
| `Space+fb` | Find open buffers        |
| `Space+fo` | Recent files (oldfiles, across sessions) |
| `Space+fs` | Symbols in current file (LSP) |
| `Space+fw` | Symbols across workspace (LSP, live) |
| `Space+ft` | List TODO / FIXME / … comments (Trouble) |
| `Space+fh` | Help tags                |

The finder is the [snacks picker](https://github.com/folke/snacks.nvim) (input on
top, preview on the right); it also backs `vim.ui.select`, so selection prompts
(e.g. branch-review menus) use the same UI.

Pickers open in normal mode in the query: `j`/`k`, `gg`/`G`, `Enter` and `q` work
straight away, `p` pastes (a copied branch name into `Alt+B w`), and `i`/`a`
start typing. Live grep (`Space+fg`/`Space+fd`) is the exception and opens in
insert, since it lists nothing until you type.

`Space+fs` / `Space+fw` search LSP *symbols* (functions, types, …) rather than
text — the "Go to Symbol" analogues. `fw` re-queries the language server on each
keystroke, so it needs an LSP attached (e.g. rust-analyzer on a `.rs` file).

`Space+fr` opens a ripgrep search in an editable buffer: type a search + a
replacement, preview matches, apply across the whole project (regex + capture
groups supported).

### Space+l — Lists (Trouble)

| Key        | Action                              |
| ---------- | ----------------------------------- |
| `Space+ld` | Workspace diagnostics               |
| `Space+lD` | Current-buffer diagnostics          |
| `Space+lr` | LSP references                      |
| `Space+ls` | Document symbols                    |
| `Space+ll` | LSP definitions / refs / impls      |
| `Space+lq` | Quickfix list                       |
| `Space+lt` | TODO comments                       |
| `]q` / `[q`, `]Q` / `[Q` | Next / previous, last / first quickfix entry, opened in the main window from any window (the agent chat included) |
| `Enter` (in the quickfix list) | Open the entry under the cursor in the main window, never over the agent chat |

---

## Code and diagnostics

### Space+c — Code

| Key        | Action      |
| ---------- | ----------- |
| `Space+ca` | Code action |

### Space+rn — Rename

| Key        | Action                                     |
| ---------- | ------------------------------------------ |
| `Space+rn` | Rename symbol (live preview as you type)   |
| `Space+rf` | Rename this file, updating imports to it   |

`Space+rn` prefills the cmdline with `:IncRename <word under cursor>`; retype
the name and every occurrence updates live in view, with the full list of
changed lines in the preview split. `Esc` aborts without writing anything.

`Space+rf` (and renaming a file with `r` in the explorer) asks the language
server to rewrite the imports pointing at the old path.

### Space+d — Diagnostics

| Key       | Action                |
| --------- | --------------------- |
| `Space+d` | Show diagnostic popup |

**Protos:** Google's AIP linter (api-linter) checks every `.proto` on open and
save, with our config (`.config/nvim/api-linter.yaml`, Java-option rules off),
never the repo's, so packages a repo opts out still show their problems. Imports
resolve from the nearest `buf.yaml` (else the git root, else the file's
directory), then googleapis' common protos. buf's own lint is hidden; buf_ls
keeps navigation, completion and compile errors, and `Space+cf` runs
`buf format`.

**Messages after a restart:** every message nvim shows (Lua errors with their
tracebacks, `:messages` output too) goes to its own
`~/.local/state/nvim/logs/messages-<YYYYMMDD-HHMMSS>-<pid>.log`; the newest 20
are kept. Writes are buffered, so a kill can lose the last few. Follow the
newest with `tail -f "$(ls -t ~/.local/state/nvim/logs/messages-*.log | head -1)"`.

### Space+u — UI toggles

| Key        | Action                                              |
| ---------- | --------------------------------------------------- |
| `Space+uh` | Toggle inlay hints (off by default; current buffer) |
| `Space+um` | Toggle the mouse (on by default)                    |
| `Space+ur` | Toggle markdown rendering in this buffer (on by default in markdown files and agent chats) |

### Space+cf — Format (conform)

Formatting is manual — nothing runs on save. See `lua/plugins/conform.lua` for
the formatter-per-filetype table; filetypes with no CLI formatter fall back to
the LSP formatter.

| Key                | Action                        |
| ------------------ | ----------------------------- |
| `Space+cf`         | Format the buffer             |
| `Space+cf` (visual)| Format the selection only     |
| `:ConformInfo`     | Show formatters for this buffer |

### Space+u — Undo tree

| Key       | Action                                          |
| --------- | ----------------------------------------------- |
| `Space+u` | Toggle the undo-tree panel (branching history)  |

Undo is persisted to disk (`undofile`), so the tree survives restarts.

### :Videre — Data as a graph

`:Videre` in a JSON, YAML or TOML buffer opens [videre](https://github.com/Owen-Dechow/videre.nvim)
in a split: nested tables drawn as linked boxes, editable in place. `g?` lists
its keys (`L`/`H` follow a link / back, `E` expand, `R` re-root), `q` closes.
Helm chart templates (filetype `helm`) aren't picked up.

---

## Tests and debugging

### Space+T — Tests (neotest)

Shifted `T`: the unshifted `Space+t` is the workspace (project tab) namespace.

| Key        | Action                       |
| ---------- | ---------------------------- |
| `Space+Tr` | Run nearest test             |
| `Space+Tf` | Run all tests in the file    |
| `Space+Td` | Debug nearest test (via dap) |
| `Space+Tt` | Toggle the summary tree      |
| `Space+To` | Show output of the last test |
| `Space+TO` | Toggle the output panel      |
| `Space+Ts` | Stop a running test          |

Pass/fail signs render in the gutter; driven by rust-analyzer runnables.

### Debug (nvim-dap)

| Key        | Action                 |
| ---------- | ---------------------- |
| `F5`       | Start / continue       |
| `F10`      | Step over              |
| `F11`      | Step into              |
| `F12`      | Step out               |
| `Space+b`  | Toggle breakpoint      |
| `Space+B`  | Conditional breakpoint |
| `Space+du` | Toggle debug UI        |

---

## Git

### Space+g — Hunks (gitsigns)

| Key        | Action                    |
| ---------- | ------------------------- |
| `Space+gd` | Toggle inline diff vs HEAD (in-buffer, no split) |
| `Space+gp` | Preview hunk              |
| `Space+gs` | Stage hunk                |
| `Space+gr` | Reset hunk                |
| `Space+gb` | Blame current line (popup) |
| `Space+gB` | Toggle inline blame       |
| `Space+gt` | Swap explorer to the git status view |
| `Space+ghi` | Browse GitHub issues (snacks picker + `gh` CLI) |
| `Space+ghp` | Browse GitHub PRs (snacks picker + `gh` CLI) |

`Space+gt` swaps the explorer's top pane to neo-tree's `git_status` source (and
back) — a changed-files list where you stage / commit per file:

| Key  | Action                          |
| ---- | ------------------------------- |
| `ga` | Stage the file                  |
| `gu` | Unstage the file                |
| `gt` | Toggle staged / unstaged        |
| `gr` | Revert (discard changes)        |
| `gc` | Commit                          |
| `gp` | Push                            |
| `gg` | Commit **and** push             |
| `gU` | Undo last commit                |

(These overlap with lazygit at `Ctrl+G` and gitsigns hunk staging above — use
whichever fits.)

Inline blame (dimmed, at end of the current line) is on by default; `Space+gB`
toggles it off/on.

### Merge conflicts (git-conflict.nvim)

Resolve conflicts **in place** in the current buffer — no 3-way diff splits, so
the window layout never moves. The plugin highlights the ours/theirs regions and
suppresses LSP diagnostics on the marker lines while a file is conflicted.
Staging / committing lives in lazygit (`Ctrl+G`).

Maps are buffer-local and only live while the file is conflicted.

| Key         | Action                     |
| ----------- | -------------------------- |
| `Space+cc`  | Keep **this one** (side under cursor) |
| `Space+co`  | Keep **ours** (HEAD)       |
| `Space+ct`  | Keep **theirs** (incoming) |
| `Space+cb`  | Keep **both**              |
| `Space+c0`  | Keep **neither**           |
| `]x` / `[x` | Next / prev conflict       |

---

## Branch review

### Review mode (Space+r)

Highlights what merging this branch into the default branch would actually
change (the merge-result diff): gitsigns marks changed lines in the sign column,
and the explorer flags changed files. Changes the default branch already has —
even if the branch made them independently — don't show. Off by default; turn it
on with `Space+rt` and approve / reject files as you go. The toggle — like the
target and all review state — is **per repo**, so each workspace tab reviews (or
doesn't) independently.

The target is picked so a stacked branch only shows its own changes. First
match wins, and the statusline says which (` feat/a · #412`):

| Statusline | Target                                                          |
| ---------- | --------------------------------------------------------------- |
| `· set`    | Your override: `Space+rb` (or `:ReviewBase <ref>`)              |
| `· #412`   | The branch's open PR base (`origin/<base>`); follows GitHub retargeting it when the parent merges |
| `· stack`  | No PR: the nearest other branch below this one that the default branch doesn't already contain |
| (nothing)  | The default branch (`origin/HEAD`, else `main` / `master`)      |

`Space+rb` reviews a range of the branch's commits, tip down to the auto target,
each marked `pushed` or `local` (✓ once approved). Pick the top ("review up
to"), then the bottom ("review from"): the top is checked out and the bottom
becomes the override. Picking the tip as the top goes back to the branch, and
`auto` as the bottom clears the override. Git refuses while you have uncommitted
changes; jj does a `jj new` on the top. `Space+rA` approves the commits under
review, by patch id, so the ✓ survives a rebase that doesn't change the diff.
From **lazygit**, `Ctrl+B` on a commit sets the same override for lazygit's repo
and hides the float.

| Key        | Action                                     |
| ---------- | ------------------------------------------ |
| `Space+rr` | Mark file / folder (recursive) approved    |
| `Space+rj` | Mark file / folder rejected (flag)         |
| `Space+ru` | Clear decision (untriage)                  |
| `Space+rt` | Toggle review mode on / off                |
| `Space+rb` | Pick a commit range: top checked out, bottom as base |
| `Space+rA` | Approve the commits under review (✓ in `Space+rb`) |
| `Space+rd` | Toggle inline diff of current file vs base |
| `Space+rD` | Toggle current file's diff: review base ↔ since your decision |
| `Space+rR` | Refresh review status                      |

`Space+rr` / `Space+rj` / `Space+ru` act on the node under the cursor in the
explorer, otherwise the current buffer. An approved file becomes "stale" if it's
edited again, and a rejected one "revised" (the flag was acted on — re-review
the fix); both keep the decision on record.

`Space+rD` (`:ReviewSinceDecision`) re-bases just the current file's gutter on
the content you last approved / rejected, so after asking an agent to change a
file you see exactly what it changed (with `Space+rd` too, inline). Press again
to go back to the review base. git only; marking stores the content as a blob
git prunes after ~2 weeks, so re-mark if it says the content isn't stored.

`Space+rd` overlays a combined inline diff on the file itself — deleted lines
shown inline, added / changed lines highlighted — against the review base
(default branch tip), instead of a side-by-side split. Works whether or not
review mode is on; it's a mode across the current buffer's repo, applying to
that repo's buffers until toggled off.

### Inbox (Space+rq)

`Space+rq` lists the open PRs in the current repo that actually need **your**
review, and `Enter` opens one as a worktree tab with review mode
already on (fetched to the PR head, targeted at the PR's base). `Ctrl+o` (or `G` in normal mode, as in lazygit) opens
it in the browser instead. Each tier lists the newest PR first. Each row shows
the diff size (`+adds -dels`) summed over the files that need review. Every
changed file falls in one review tier:

| Tier        | Files                                                                                           |
| ----------- | ----------------------------------------------------------------------------------------------- |
| `spec`      | `.md`/`.txt` files whose name contains `spec` or `intent`                                       |
| `proto`     | `*.proto`                                                                                        |
| `code`      | anything not in another tier                                                                     |
| `test`      | `*_spec.*`, `*_test.*`, `test_*.py`, `*.test.*`, `*.spec.*`, `*Test.*`, `tests/`, `__tests__/`, `spec/` |
| `docs`      | `linguist-documentation`, or `.md`/`.markdown`/`.rst`/`.adoc`                                  |
| `generated` | `linguist-generated`, or a lockfile (`Cargo.lock`, `uv.lock`, …); left out of `+adds -dels`      |

Attributes come from `.gitattributes` on the base branch; `=false` on either
linguist attribute keeps a file out of that tier, and `review-tier=<tier>`
overrides everything. The preview reads `**+690 -100** · 20 spec · 100 proto ·
410 code · 260 test · 9.4k generated` (lines touched per tier, zero tiers left
out). The greeter's PR header draws the same line for the checked-out branch, with
attributes from the checkout itself and a bar coloured by tier: reviewed tiers
fill it, generated trails dimmed and capped at half its width. triage leaves
`linguist-generated` files out of the branch's diff, so there generated is the
lockfiles only.

The queue refreshes in the background every 5 minutes for every repo with an
open tab (and when you leave review mode), so the picker opens instantly from
that cache — its title says how old it is, and a list over a minute old is
refreshed behind it. The greeter's queue window shows the counts
(`1 back to you · 12 need you · 3 for your team`; PRs waiting on their authors aren't counted), and under them the
[outbox](#outbox-spacerm) counts. When the branch's PR is one of yours, the
greeter's stack window lists its stack (PRs targeting each other's branches;
one row for a PR on its own) top first, down to the
branch the bottom one targets: `◉` marks the checked-out branch's PR, each row
shows its [outbox](#outbox-spacerm) tier (or `draft`) and checks (`✓` `●` `✗`),
and a PR forked off one lower down says `on <branch>`. It reads the same
background fetch, so it is as fresh as `Space+rm`.

| Tier          | Means                                                              |
| ------------- | ------------------------------------------------------------------ |
| `back to you` | You requested changes and it has new commits, or you were re-requested after approving — or you only commented and since then the author pushed, replied or re-requested you |
| `needs you`   | Requested by name, and you own files no other owner has approved — or you were asked by name and own nothing |
| `your team`   | A team of yours owns unapproved files, but nobody named you        |
| `waiting`     | You only commented, and nothing has happened since: the author's turn |

Hidden: drafts, your own PRs, anything you approved or rejected at its current
head, and anything where another code owner's approval already covers every
file you could approve. A stale approval stays hidden (it still counts) unless
you're re-requested.

In the inbox picker, `Alt+c` marks a PR as replied to without
commenting (it moves to `waiting` until the author pushes, replies or
re-requests you), and `Alt+x` mutes it until you're next requested by name (a
team's request doesn't count). Both are kept on this machine only.

Broad teams can be excluded per repo — they then only count when you're named:

```bash
git config --add reviewqueue.excludeTeam org/team
```

### Outbox (Space+rm)

The other way round: `Space+rm` lists **your** open PRs in the current repo by
what they're waiting on. `Enter` opens the branch as a worktree
tab, with review mode on and the PR comments shown only if there are threads
to answer or resolve. `Ctrl+o` (or `G` in normal mode) opens the PR in the browser. It comes
from the same background fetch as the inbox, and the greeter shows
`2 to fix · 1 ready to merge · 3 to finish · 1 in merge queue` (PRs only
waiting on reviewers aren't counted there).

| Tier        | Means                                                                 |
| ----------- | --------------------------------------------------------------------- |
| `to fix`    | Checks failing, changes requested, review threads where someone else has the last word, merge conflicts, or the merge queue threw it out (not when you removed it yourself) |
| `to merge`  | A code owner has approved every file (CODEOWNERS, as GitHub enforces it), and it targets the default branch. Pending checks / behind base are noted |
| `to finish` | A draft, or loose ends: unresolved threads you've answered, or that new commits made outdated |
| `queued`    | In the merge queue (with its position), or auto-merge is on — open threads don't hold it up |
| `waiting`   | Awaiting reviewers (names the owners still missing), or stacked on another PR (`stacked on #N` — GitHub retargets it when that one merges) |

A draft is always `to finish`, with anything else wrong noted
(`draft, checks failing`). The preview names the failing checks.

### PR comments (batched review)

With review mode on, drop line comments in your normal buffers. New comments
queue as **local drafts** (rendered inline in a dimmer hue) rather than posting
one-by-one, so a whole pass goes out as a single GitHub review — no
notification per line. Review mode shows **only your drafts** by default;
everyone else's comments are opt-in with `Space+rh` (per repo, and off again the
next time review mode turns on).

| Key        | Action                                                    |
| ---------- | --------------------------------------------------------- |
| `]r` / `[r` | Jump to next / prev PR comment                           |
| `Space+rc` | Draft a comment on the line (or visual range)             |
| `Space+rl` | List all comments + drafts in a jumpable overview split   |
| `Space+re` | Edit the comment / draft on the line (asks if several)    |
| `Space+ra` | Reply to the comment thread on the line (posts now)       |
| `Space+rk` | Resolve / unresolve the thread on the line                |
| `Space+rx` | Discard the draft on the line                             |
| `Space+rS` | Submit all drafts as one review                           |
| `Space+ry` | Yank all drafts to a register                             |
| `Space+rC` | Refresh PR comments from GitHub                           |
| `Space+ro` | Toggle showing outdated comments (anchor line gone)       |
| `Space+rs` | Toggle showing resolved-thread comments                   |
| `Space+rh` | Show / hide PR comments for the repo (drafts always show) |

Submit infers the verdict from the triage rollup (`Ctrl+E` in the compose split
cycles it to override; the winbar then names the inferred one): any live
rejection → **request changes**, all approved → **approve**, anything still
untriaged → **comment**. So an early submit goes out as a plain comment batch,
and only firms up to approve/request-changes once nothing's pending. A short
compose split at the bottom (move in/out with `Ctrl+J`/`Ctrl+K` like any window)
shows the verdict in its winbar and takes an optional summary (`Ctrl+S`
sends even when empty, `q` cancels); a bare approval with no summary defaults to
"LGTM". Drafts clear on a successful submit, so continuing the review starts a
fresh batch. Replies and edits to already-posted comments still go out
immediately.

Outdated comments (GitHub dropped their anchor line) show by default, tagged
`(outdated)`; resolved-thread comments are hidden by default. Toggle each with
`Space+ro` / `Space+rs` once PR comments are on with `Space+rh`. The
review-mode status string (top-left) shows the target branch, plus a 💬 and
which comment categories are on show while PR comments are.

---

## File explorer

The left column stacks two neo-tree windows: the file tree on top and a symbols
outline (`document_symbols`) below it — a live, LSP-driven tree of the focused
file's functions / types you can jump through. All keys in the sub-tables below
are inside the tree; `?` shows the full, live list.

| Key       | Action                          |
| --------- | ------------------------------- |
| `Space+e` | Toggle explorer + outline       |
| `Space+E` | Reveal current file in explorer (outside the workspace, e.g. a crate: float of its project instead; the tree never re-roots) |

**Open & navigate**

| Key             | Action                               |
| --------------- | ------------------------------------ |
| `Enter`         | Open file / expand folder            |
| `S` / `s`       | Open in horizontal / vertical split  |
| `t`             | Open in a new tab                    |
| `w`             | Open via the window picker           |
| `P`             | Toggle a floating preview of the file |
| `C` / `z`       | Collapse this node / all nodes       |
| `e`             | Toggle auto-expand width (fit longest name) |
| `.` / `<BS>`    | Set tree root here / go up a level   |
| `R`             | Refresh the tree                     |

**Search & filter**

| Key      | Action                                              |
| -------- | --------------------------------------------------- |
| `/`      | Fuzzy filter the tree (live; `Esc` to keep, `C-x` clears) |
| `#`      | Fuzzy *sort* (fzy) without hiding non-matches       |
| `D`      | Fuzzy filter within a chosen directory              |
| `f`      | Filter on submit (type, `Enter` to apply)           |
| `C-x`    | Clear an active filter                              |

In the filter popup, `C-n`/`C-p` (or ↓/↑) move through matches, `S-Enter` keeps
the filter after selecting, `C-Enter` selects and clears it.

**File operations**

| Key       | Action                                    |
| --------- | ----------------------------------------- |
| `a` / `A` | Add file (trailing `/` = dir) / add dir   |
| `r` / `b` | Rename / rename just the basename         |
| `d`       | Delete                                     |
| `c` / `m` | Copy / move (prompts for destination)      |
| `y` / `x` | Copy / cut the file to neo-tree's clipboard |
| `p`       | Paste clipboard here (`C-r` clears it)     |
| `i`       | Show file details (size, times, perms)     |

**Copy a path to the system clipboard** (custom — `y` above copies the *file*):

| Key  | Copies                          |
| ---- | ------------------------------- |
| `gy` | Path relative to the cwd        |
| `gY` | Absolute path                   |

`gw` (custom) opens the node's directory as its own
[workspace](#workspaces) tab — the directory itself, or a file's parent.

**Git, ordering & sources**

| Key          | Action                                            |
| ------------ | ------------------------------------------------- |
| `]g` / `[g`  | Jump to next / prev git-modified file             |
| `o` then …   | Order by: `c`reated `d`iagnostics `g`it `m`odified `n`ame `s`ize `t`ype |
| `H`          | Toggle hidden / gitignored files                  |
| `<` / `>`    | Previous / next source (files ↔ symbols)          |
| `?` / `q`    | Show all mappings / close the window              |

### Explorer git status glyphs

| Glyph | Meaning             |
| ----- | ------------------- |
| `M`   | Modified (unstaged) |
| `✓`   | Staged              |
| `?`   | Untracked           |
| `D`   | Deleted             |
| `R`   | Renamed             |
| `U`   | Unmerged (conflict) |
| `◌`   | Ignored             |

### Explorer review indicators

| Glyph | Meaning                                                                   |
| ----- | ------------------------------------------------------------------------- |
| `●`   | Changed on this branch, not yet triaged                                   |
| `✓`   | Approved and unchanged since                                              |
| `✗`   | Rejected / flagged, unchanged since                                       |
| `↻`   | Was rejected, then edited — re-review the fix                             |
| `✎`   | Was approved, then edited — re-review it (`Space+rD` shows what changed)  |
| 💬    | Has unsent drafts, or PR comments once shown (review mode on)             |

Folders show the highest-priority child status, ordered by what needs *your*
attention: revised > stale > changed > rejected > approved. So a folder surfaces
work still to do (won't read as done while it holds changed/stale/revised
files), an open flag (rejected) outranks a clean `✓`, and it only shows `✓` once
every changed file under it is approved.

---

## Terminal

Terminals run natively in nvim buffers — full vim normal mode over real
scrollback, and Claude Code renders cleanly (nvim 0.12+ fixed the TUI munging).

| Key                    | Action                                                |
| ---------------------- | ----------------------------------------------------- |
| `Ctrl+T`               | Toggle the side terminal; from a terminal, `Ctrl+N` first |
| `Ctrl+G`               | Toggle the git TUI (lazygit), from terminals too              |
| `Ctrl+Shift+G`         | Open the git TUI in a picked project (`Ctrl+N` first from a terminal) |
| `Ctrl+N` (in terminal) | Enter terminal-normal mode (then `gf` jumps to a ref) |
| `Ctrl+N` (in an agent chat's prompt) | Leave insert mode, as from a terminal |
| Other `Ctrl` keys (in an agent chat's prompt) | Run their normal-mode mapping (`Ctrl+B`, `Ctrl+T`, `Ctrl+H/J/K/L`, ...) as from a terminal; with none, the editing keys (`Ctrl+W`, `Ctrl+U`, `Ctrl+R`, `Ctrl+O`, `Ctrl+G`) stay and the rest type nothing |
| `Ctrl+V`, `p`, `P` (in an agent chat's prompt) | Paste the clipboard; an image or files copied (on Windows under WSL, macOS or Wayland), or a copied path to a file, is attached to the next message instead. `"ap` still puts register a |
| `Ctrl+Space` (in an agent chat's prompt or chat) | Listening on or off for this chat (one chat at a time; personal desktop only): speak, and the words show greyed in the prompt as they are heard; after a 1.5 s pause what you said, transcribed offline by whisper.cpp, is added to the prompt and sent. Talking over the voice hushes it: while listening, the mic is echo-cancelled through a PipeWire instance of its own, so the "Echo-cancelled microphone (voice mode)" source exists only then. The prompt's title shows `voice: listening`, `hearing` or `transcribing`; the daemon logs to nvim's log dir as `agent-voice.log` |
| `Ctrl+Alt+Space` (in an agent chat's prompt or chat) | Listening for what is said to Claude, on or off for this chat (shares the mic with `Ctrl+Space`: one or the other): only what follows "Claude" in an utterance is shown and sent ("...the door opens. Claude, add three goblins" sends "add three goblins"); anything else said is dropped, never sent or kept. The prompt's title shows `voice: listening for Claude` |
| `Ctrl+Shift+Space` (in an agent chat's prompt or chat) | Reading aloud on or off for this chat, apart from listening (one chat at a time): the agent's reply is read in Pocket TTS's Charles voice, on the CPU (its prose: no code, tables or tool calls; a permission request in one line); words the voice says badly (nixpkgs, SHA, JSON...) are respelled from the table in `lua/util/pronunciation.lua`, hushed when a prompt is sent or this is switched off. The prompt's title shows `voice: reading aloud`, or `speaking` while it talks |
| `Space+v{motion}` / `Space+vv` / `Space+v` (visual) | Read the text aloud in voice mode's voice, in any buffer, cutting off whatever is being read: a motion (`Space+vip` a paragraph), the line, or the selection; respelled as replies are |
| `Space+v.` / `Space+vq` | Read the last reply read aloud again from its start (as when it was cut off), until the next prompt; stop what is being read, leaving reading aloud on |
| `/resume [id]` (in an agent chat's prompt) | Restore a saved session of this provider: a picker, or the given session id; asks whether to keep the current chat in the background |
| `<leader>y` (visual, side terminal) | Yank the selection joined into one line — for wrapped commands in Claude Code output (pty soft-wraps in shell output join automatically on any yank) |

**lazygit copy-to-clipboard:** `Ctrl+O` copies the selected item — branch name in
the branches panel, commit SHA in the commits panel, path in the files panel. In
the commits panel `y` opens a menu to pick which attribute (hash / subject /
author / …).

### Terminal tabs

tmux-style tabs in the side terminal: one fills the slot, the others stay alive
but hidden. The `Ctrl+B` prefix works straight from the terminal (and from normal
mode). `Ctrl+T` toggles the terminal from normal mode (`Ctrl+N` first). A
titled tab strip shows across the top of each terminal window.

`Ctrl+B t` opens a terminal in the editor area too (`Ctrl+O` goes back to the
file). Every terminal window shares the same tabs: picking one shown in the
other window swaps the two. `Ctrl+B` acts on the terminal you're in, or from the
editor on the one you used last; its strip has the bright tab.

Slots 1–9 are **per workspace** (see [Workspaces](#workspaces)): each project tab
has its own nine, spawned in that project's directory, and closing the project
tab with `Space+tx` shuts its shells down.

| Key           | Action                                            |
| ------------- | ------------------------------------------------- |
| `Ctrl+B 1-9`  | Switch to tab N (creates it on demand)            |
| `Ctrl+B c`    | New tab in the next free slot                     |
| `Ctrl+B t`    | Open a terminal in the current window (the most recent tab not on screen) |
| `Ctrl+B o`    | Jump to the next terminal window                  |
| `Ctrl+B "` / `Ctrl+B %` | Split the terminal below / right into a new shell (from the side panel, the pane stays in its column) |
| `Ctrl+B x`    | Kill the pane: its shell and its window           |
| `Ctrl+B arrows` | Move to the pane in that direction (`Ctrl+K` from the top terminal pane goes to the program instead) |
| `Ctrl+B z`    | Zoom: the current window (terminal, editor or explorer) fills the screen; again (or entering another split) puts it back |
| `Ctrl+B Z`    | Maximise: the side terminal takes the main window and the panel closes (explorer stays); again, from that terminal (or an agent chat's prompt), docks it back and the file returns. From a zoomed window it unzooms first |
| `Ctrl+B &`    | Kill the current tab                              |
| `Ctrl+B . N`  | Move the current tab to slot N (`.` then `1-9`)   |
| `Ctrl+B m N`  | Move the current tab to workspace N (the number on its label; you follow it) |
| `Ctrl+B a`    | New agent chat (agentic.nvim) as a tab in the next free slot, started in the workspace's directory, its prompt under the chat; `Ctrl+T` hides it as a terminal (`q` is unbound); killing the tab (`Ctrl+B &`) ends the session; `Ctrl+C` in any of its windows stops the agent's reply while it is generating, else the sub-agents it left running in the background (Claude Code stops those with `Ctrl+X Ctrl+K` twice), keeping what you typed |
| `Ctrl+B A`    | Agent view: every agent across all workspaces, blocked first; the row's key jumps to it |
| `Ctrl+B f`    | Referenced files: toggle a list under the terminal of the files its agent read, edited or named, newest first (see below) |
| `Ctrl+B n`    | Hide or show the tour's note above its list (see Tours below) |
| `Ctrl+B r`    | Mark this terminal's agent read: an empty circle, whatever its state, until it next reports one |
| `Ctrl+B u`    | Mark it unread: a question mark until it next reports a status (or `Ctrl+B r`) |
| `Ctrl+T`      | Toggle the side terminal (`Ctrl+N` first from a terminal) |

**Seen agents.** A finished agent's tick turns into an empty circle once you
enter terminal mode in its terminal (going to it with `Ctrl+B N`, the agent
view or `Alt+N` does). Its next turn brings the tick back.

**Yanking Claude's replies.** A yank from a terminal comes back as the lines
Claude wrote, not the rows it wrapped them into: the `line-end-marks` plugin
ends every real line of a reply with a return arrow (↵), and the yank drops it
and joins the rows that lack one. Tool output and tables are left as they are.

**Background tasks.** When an agent starts background commands (Claude's
`run_in_background` Bash), a list opens under its terminal with one line per
task: what it is, how long it has run, and pass/fail counts (or the last line of
its output). It follows the terminal's tab, and finished tasks stay until the
session ends or you dismiss them.

| Key (in the list) | Action                                                    |
| ----------------- | --------------------------------------------------------- |
| `Ctrl+J` / `Ctrl+K` | Into the list from the terminal / back up               |
| `Enter`           | Open the task's output in a pane above: a normal buffer (search, yank, motions) that follows new output while the cursor is on the last line (`G`); `q` closes |
| `x`               | Dismiss the task                                          |

**Subagent progress.** While a Claude session has subagents, the
`claude-plugins/subagent-progress` mod draws a band above its prompt with one
row per agent: its description, `repo:branch` (its worktree's when isolated),
commits since the HEAD it started on with the latest subject and age,
uncommitted files, and how long it has run. A finished agent's row is ticked
and stays five minutes.

**Referenced files.** `Ctrl+B f` opens a list under the terminal of the files its
agent's session has read, edited or pointed at (`path:line` in its replies),
newest first and each once, at the line it last named. It follows the terminal's
tab and catches up when the agent writes more. Agents open a file themselves
with `nvim-open <path>[:line[:col]]`: at once, focus staying put, when I can see
that agent and I'm not editing a file; otherwise it waits as a `↪` row in its
tour list (see Tours below) for `Enter`.

| Key (in the list) | Action                                                    |
| ----------------- | --------------------------------------------------------- |
| `Enter`           | Open the file in the main window, at its line             |
| `q`               | Close the list (as does `Ctrl+B f` again)                 |

**Tours.** An agent leads me through several places with its tour tool (the
`tour` mod): the steps dock as a list under that agent's own terminal, and the
first step opens as soon as the terminal is in view, unless I'm editing a file
then, when it waits for `Enter`. Above the list, the note
of the step under the list's cursor renders as markdown; the cursor moves to
each step as it opens, and moving it along the list reads ahead. Each of my
prompts tells the agent which step I'm on and which I've visited; no agent
sees another's tour. In plain Claude Code the tour is a pane with a Dismiss
button.

| Key (in the tour) | Action                                                    |
| ----------------- | --------------------------------------------------------- |
| `Enter`           | Open the step or waiting `↪` jump under the cursor in the main window |
| `q`               | Dismiss the tour and its waiting jumps, from the list or the note (the agent is told on my next prompt) |
| `Ctrl+B n`        | Hide or show the note                                     |

**Triage state.** While branch review mode is on in an agent's repo, the
`triage-state` mod tells the agent on my next prompt where the review stands:
the base, and each file approved, rejected, edited since my decision or not
reviewed yet. It speaks only when that changed since it last did, and once
more when review mode goes off.

---

## Fish

### fzf.fish — fuzzy pickers

Fuzzy-search pickers ([fzf.fish](https://github.com/PatrickF1/fzf.fish)) that
insert the selection into the command line. Inside any picker: type to filter,
`Tab` multi-selects, `Enter` inserts, `Esc` cancels; a preview pane shows file
contents / diffs / values.

| Key          | Search                                        |
| ------------ | --------------------------------------------- |
| `Ctrl+R`     | Command history                               |
| `Ctrl+Alt+F` | Files & directories (recursive from cwd)      |
| `Ctrl+Alt+L` | Git log (preview shows the commit)            |
| `Ctrl+Alt+S` | Git status (preview shows the diff)           |
| `Ctrl+V`     | Shell variables (preview shows the value)     |
| `Ctrl+Alt+P` | Processes (inserts the PID)                   |

### autopair

Typing `(` `[` `{` `"` `'` auto-inserts the closer and leaves the cursor
between; backspace deletes an empty pair, and typing the closer skips over an
existing one.

---

## tmux

Prefix = `Ctrl+B`.

### Windows

| Key                     | Action                   |
| ----------------------- | ------------------------ |
| `Ctrl+B c`              | New window               |
| `Ctrl+B n` / `Ctrl+B p` | Next / prev window       |
| `Ctrl+B 1-9`            | Jump to window by number |
| `Ctrl+B ,`              | Rename window            |
| `Ctrl+B &`              | Close window             |

### Panes

| Key                 | Action                        |
| ------------------- | ----------------------------- |
| `Ctrl+B %`          | Split vertically              |
| `Ctrl+B "`          | Split horizontally            |
| `Ctrl+B arrow keys` | Move between panes            |
| `Ctrl+B x`          | Close pane                    |
| `Ctrl+B z`          | Zoom pane (toggle fullscreen) |

### Session

| Key           | Action              |
| ------------- | ------------------- |
| `Ctrl+B d`    | Detach session      |
| `Ctrl+B r`    | Reload tmux config  |
| `tmux attach` | Reattach to session |

### Scroll

| Key        | Action            |
| ---------- | ----------------- |
| `Ctrl+B [` | Enter scroll mode |
| `q`        | Exit scroll mode  |

---

## dotfiles

An ordinary git repo at `~/.dotfiles`; home-manager symlinks the app config
into `$HOME`. Edit the files in the repo (or through the symlinks) and commit
with plain git:

```fish
cd ~/.dotfiles
git add .config/nvim/lua/plugins/foo.lua
git commit -m "message"
git push
```
