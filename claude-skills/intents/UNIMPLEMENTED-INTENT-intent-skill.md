### The /intent skill

This intent is NON-EXHAUSTIVE.

Goal:

[Write an INTENT file from a discussion, in my words.]

Context:

I [find] writing the intent unnatural. I like to have the solution come out
through discussion with the agent. Whereas the intent feels more like input
treating the agent as a compiler.

You could of course easily write the intent based on what I say but I find that
you either over rephrase or underrephrase me.

Requirements:

- … it needs to be my words but it needs to have the format of an intent
- [Every line is my words, exactly, chosen and ordered under the intent
  headings.]
- [Anything the agent adds goes in brackets: a missing subject, a pronoun turned
  into its noun, a connecting word.]
- [Cuts are shown with an ellipsis.]
- You should also correct typos. [A corrected typo goes in brackets too.]
- [Scope markers like (Defer) and (Accept for now) are added only where I said
  that.]
- For the case where I agree to something you said you should just [bracket]
  the whole thing.
- [A short script removes the brackets and ellipses, then confirms every
  remaining piece appears word for word in my messages in the session
  transcript.]
- I also don't like just scattering these in the root of a project. Because one
  project could easily have many. [Intents live in an `intents/` folder in the
  project.]
- I think we should keep Peter's filenames. [`UNIMPLEMENTED-INTENT-<topic>.md`
  until the code meets it, then renamed to `INTENT-<topic>.md`.]
- We should also update [post-process] to do this skill and have a sub-agent
  verify that the intent is implemented
- The skill should be `/intent`
- I actually think there should be a short thing at the end[ saying that
  brackets and ellipses mark Claude's edits.]

[] and … indicate claude edits
