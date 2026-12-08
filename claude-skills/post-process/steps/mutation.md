# Mutation testing

Prove the change's tests catch the change's behaviour by breaking it, and add
or strengthen tests where they don't.

1. Read `git diff <base>..HEAD` and find the repo's test command.
2. Prefer the language's established mutation tool, scoped to the diff:
   `cargo mutants --in-diff`, Stryker (`--mutate` on the changed files),
   `mutmut` (`paths_to_mutate`), `go-mutesting`. Get it with `nix-shell -p` or
   the project's package manager if it's missing, without adding it to the
   project.
3. With no such tool, break by hand: for each behaviour the diff adds or
   changes (a branch, a condition, a return value, a boundary), make the
   smallest edit that changes it, run the tests that should notice, and record
   whether they failed. Do every break in a throwaway `git worktree add` under
   the scratchpad, never in the repo's working tree, and remove it after.
4. Ignore mutants that can't change behaviour (equivalent mutants, logging,
   messages). Don't chase coverage of code the diff didn't touch.
5. For each surviving mutant, add or tighten a test so it fails. Follow the
   repo's existing test style. Confirm the new test fails against the mutant
   and passes against HEAD.
6. Run the full suite, then commit the tests: one commit, saying which
   behaviours were untested.

Report: the mutants run, which survived, which you killed with which test,
and any you left alive and why.
