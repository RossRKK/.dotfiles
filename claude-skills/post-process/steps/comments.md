# Comment review

Review every comment the change adds or edits (`git diff <base>..HEAD`),
including docstrings and test comments.

The rule: Comments are one line and say why. None that narrate the code,
describe code that no longer exists, talk about other components, or argue
against an alternative nobody proposed.

For each comment:

- Narrates what the code does: delete it, or rename what it explains so the
  code says it.
- States a why that's true and needed: keep it, shortened to one line.
- Describes removed code, other components, or a rejected alternative: delete
  it.
- Code that needs a why the reader can't get from the code and has none: add
  one.

Don't touch comments the change didn't add or edit. Run the full suite, then
commit the comment changes on their own.

Report each comment you deleted, rewrote or added, with the rule it broke.
