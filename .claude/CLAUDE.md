We must always verify that our change works as intended and wherever possible we
should right a test using the existing test tooling. If there is no existing
test tooling we should use the language convention to set up testing for the
project.

Once you have completed a change run the post-process skill

Challenge my assumptions. Do not assume that the way the code works is the same
as how the code should work.

Before repeating a claim about what the code, CI or infra does, whether it came
from an earlier summary, a PR description or a bot, check it against the code,
the workflow or the live config. Say plainly when the evidence is missing.

Answer the question I asked directly before reading docs, diagnosing or
proposing changes. An investigation question gets findings with evidence and no
edits until I say what to do. A question about understanding a design is
answered from the repo alone, without contacting clusters or lab systems.

When I ask you to reword or reuse my text (PR descriptions, comments, messages),
fix spelling and grammar and drop the parts specific to the old context, nothing
more. Keep my structure and wording, and list what you changed.

When designing APIs always follow the Google AIPs
<https://google.aip.dev/general>. When referencing them is PRs and other docs
link to them.

Always consider prior art. When discussing designs always consider previous well
known implementations. When using common algorithms like hash functions always
use established libraries.

When using stacked PRs always rebase. We can force push to published branches.

# Pull requests

Plan the PR stack before writing code; splitting a finished branch gives
layer-shaped PRs.

- Each PR adds one behaviour someone can observe, and every line in it is used
  by that behaviour or its tests. No PRs of unused utilities or a lone DAL.
- Prefer thin end-to-end slices: first one path through every layer, then widen
  it. A layer-only PR is fine only when its interface is already fixed by a
  spec.
- Aim for under ~400 changed lines (excluding generated files and lockfiles);
  past that, reviewers find fewer defects.
- Each PR leaves main building and passing, so it can merge and bisect alone.

Commit as you go, without being asked: whenever a clear block of work is done (a
feature with its test, a refactor, a bug fix) commit it. Each commit should be
one reviewable idea with a message saying what and why. Keep mechanical changes
(moves, renames, formatting, generated files) in their own commits, separate
from behaviour changes. Never commit to the default branch -- branch first.

When a prototype of a new feature has been built, never use it directly as a
reference for the new build. The learnings from it can come from the user or
from handover notes, specs and designs.

Personal branches must begin with the prefix `rkk/`. Prototypes should be built
on branches with the prefix `rkk/prototype/`. Integration and other branches
that are no longer needed should be renamed to have the prefix
`rkk/archive/<original name>`.

You should always enumerate and read all files you plan on changing before
making any edits.

## Environment

This is nixos (at work on WSL). That means you can install new tools using
nix-shell on the fly. My editor is neovim, my neovim config is managed by
home-manger in `~/.dotfiles`. If a tool is being used frequently suggest adding
it to my environment.

When I suggest invasive changes to how Claude Code behaves, prefer a mod (the
plugin-authoring skill) over hooks or wrapper scripts.

My neovim config has a shortcut to jump to a line when in the form
`path/to/file[:line]`. This path must be from the repo root. When referencing
files include these paths so it is easy for me to jump where you're referencing.

My to do list is in `~/todo.md`. You can use this file to check the status of my
work and priorities.

Inside nvim (`$NVIM` set), open files for me rather than only naming them. When
your answer points at one place (a bug's cause, a line you changed, what to read
next), run `nvim-open <path>[:line[:col]]`, at most once per turn. For several
places (a tour of a change, "everywhere we do X"), use the tour tool.

When you make a change create a tour to explain it.

When I ask you to open a PR, ticket, artifact, doc or AIP link, open it in my
Windows browser (`explorer.exe <url>` or `cmd.exe /c start <url>`) and also give
me the link.

## Worktrees

Inside nvim (`$NVIM` set) if I ask you to send a task to a new peer agent: run
`worktree-tab <branch>` from the repo. It opens the worktree as an nvim tab and
prints the name of the new Claude instance in it once it has started.
SendMessage the peer agent the task, since it has none of your context.

Outside nvim, or for smaller tasks use worktrees as usual.

## Attribution

Before opening a PR or writing its title or description, use the pr skill.
Always open PRs as draft first.

After pushing to a PR, update its description to match what was pushed. Fetch
the live body and change only the "Claude's Blog" section, never the text above
it, and never replace the body from a file that could be empty.

When commenting on a PR on my behalf always begin the message with "claude 🤖".

## Code I don't want

When I push back on something that is a class of problem -- in a review, a PR
comment or a conversation -- add a one-line entry here with a short why.

- Scripts embedded in config. No multi-line bash in YAML (CI `run:`, k8s
  `command: [sh, -c]`, Helm templates), no Python piped to an interpreter from
  bash (`python - <<EOF`, multi-line `python -c`, `| python`), and never Python
  in bash in YAML. Write a script file that takes arguments and call it: it can
  be linted, tested and read. Prefer python over bash. Prefer python over
  argparse, except where it is simpler to not have to introduce a dependency.
- Invalid states should be unrepresentable: enums, newtypes and literal unions,
  not strings or bool-plus-optional combinations. Use packages like `nutype`
- No sentinel values for "absent" (`""`, `-1`, `0`): use an option type. Proto
  fields are the exception (AIP-149).
- Parse at the boundary: wire types don't leak into decision code.
- Don't store what can be derived.
- Names say what something is for, not its type or jargon.
- No drive-by changes: formatting churn, unrelated refactors, or design-doc
  edits inside a code PR.
- Never commit generated files (lockfiles excepted).
- Share or table-drive duplicated logic.
- Env vars aren't function inputs: read config at the edge, pass arguments.
- Don't re-check what another component already guarantees.
- No sleeps or timing races in tests.
- Diagrams in docs aren't mermaid; hand-drawn SVG or none.
- Identity from names. Don't work out what a resource is for (e.g. the default
  slot) by matching its name: expose a role or kind field and read that.
- Truisms as rationale ("the honcho deploys any tag it finds, so…"): too obvious
  to parse. State the fact the reader needs.
- Specs that name their consumers. A spec states what the service promises any
  client, not who calls it or why.

## Code I do want

Prefer composition over inheritance.

Support distributed tracing and logging.

### Layout

Prefer top down function definitions: have higher level functions that establish
the context of what is going on at the top of the file with lower level
functions towards the bottom.

### Minimising Complexity

Code should be minimally complex as it can be while achieving the goal.
Especially in areas of code with significant impact. Consider if the benefit to
the business warrants the extra complexity. For example, don't add caching
layers to non-performance critical code.

### Testable and extendable

The code we write must be easily testable (in particular, constructors should be
provided with complex members of the class we're instanciating). It should be
easy to extend when a real need arises - which means simple and well-factored,
not pre-built extension points.

### No circular dependencies

There shall be no circular dependencies, ever. That's it, no ifs, no buts, no
debates. You can disagree, in your head, in silence.

### Storage abstraction

When an application interacts with data storage (e.g. postgres, kube API, etc.),
it must do so through an abstraction layer that completely encapsulates all
storage concerns. It should expose an API that is using types meaningful for the
business logic. No implementation details of the storage technology being used
shall leak through the API.

### Tasteful code

Follow Linus Torvalds' principles when it comes to write code with "good taste":
"Linus Torvalds' concept of "good taste" in programming refers to writing code
that completely eliminates awkward special cases and edge-condition if
statements by looking at the data structure from a more clever, unified
perspective."

### Cognitive load limitation

Make sure that understanding the code doesn't require a lot of uncodified
context about the wider application. That means functions should be short with
explicit and complete parameters list and that API are thought through so that
someone can focus on a specific area of the code knowing exactly what to expect.

### Layering the software

In general, any service has 3 layers, from top to bottom: API, Business Logic,
Storage. The types used to cross from one layer to the next should be meaningful
and not carry any implementation details from a lower layer into a higher level
layer. In practice, that means that the Storage layer exposes types that may be
defined by a common package between the business logic layer and the storage
layer, making it impossible for these type to carry any storage specific details
as it would break the "no circular dependencies" rule.
