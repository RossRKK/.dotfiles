# Code review

Review the change (`git diff <base>..HEAD`) as a reviewer seeing it for the
first time, for correctness and code quality, and fix what you find.

1. Read the diff, then the changed files in full and whatever they call or are
   called by, until you understand what the change does.
2. Look for bugs first: wrong conditions, unhandled cases, broken error paths,
   races, resource leaks, behaviour that contradicts the code's own docs or
   tests.
3. Then quality, judged against the rules in your CLAUDE.md files: needless
   complexity, duplication, special cases a better data structure would remove,
   invalid states the types allow, leaking layers, dead code.
4. Only touch what the change introduced. Note problems in older code in your
   report instead.
5. Fix each finding you're confident in, run the full suite, and commit each
   fix on its own with what was wrong and why. Leave design-level findings
   (ones that need the author's intent to settle) unfixed.

Report each finding: fixed (with its commit) or left, and why.
