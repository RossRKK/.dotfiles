### Branch owners

This intent is NON-EXHAUSTIVE.

Goal:

I think we should switch to a model of tracking which agents own which branches.

Requirements:

- If there is a current active tab in an agents worktree then we don't auto resolve anything [on its branches].
- If I try to open a branch I get sent to the agent who owns the branch.
- [A branch is owned by the worktree that most recently checked it out, read from each worktree's HEAD reflog rather than stored.]
- The main checkout should only own master …
- [Hold every PR in a stack if any branch of the stack is owned by a worktree with an open tab.]
- … open tabs are my mental model [of an active agent].
- [pr-resolver's throwaway worktrees never own a branch.] I hope they're worktrees
- [When opening a branch lands in its owner's worktree while that is on another branch,] I think we should put a message in the prompt and or pop up a notification saying what happened.

[] and … indicate claude edits
