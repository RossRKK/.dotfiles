# Rename the misread names

Below this brief is a report from a reader who guessed what each name in the
change means from the diff alone. Find the names it got wrong or couldn't
read, and rename them.

1. For each row, read the code around the name until you know what it really
   holds or does.
2. A name needs renaming when the guess is wrong, `don't know`, or `unsure`
   and vague. A right guess, even `unsure`, keeps its name.
3. Choose a name that says what it's for, not its type or jargon, in the
   repo's naming conventions. Check the new name doesn't clash.
4. Don't rename what the change didn't introduce, or anything that's part of a
   published API, wire format or stored schema: report those instead.
5. Rename every use: prefer the language server or a refactoring tool over
   text replacement. Run the full suite.
6. Commit the renames on their own, mechanical commit, listing old → new.

Report each name you renamed (old → new, and what the reader thought it was)
and each misread name you kept, with why.
