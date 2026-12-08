### Voice mode: keeping the headphones awake

This intent is NON-EXHAUSTIVE.

Goal:

There's a thing where my headphones go to sleep, and then the first time you
play a voice clip, we miss the first second

Context:

in a previous conversation, you said you could fix that … [by keeping the]
connection alive, but it would drain the battery.

Requirements:

- My thinking is we should do that, but only kind of, and we keep the
  connection alive, but once, if there's been no activity for a minute, we stop
  it, and then if there's activity again, we just resume again.
- So, the issue goes away if the back and forth is reasonably short, maybe more
  than a minute, but that kind of, maybe five minutes, that kind of time between
  playing
- if I'm speaking, … you should activate the headphone thing
- if Claude is generating … and read aloud [mode] is on, we should start
  sending nothing to the headphones so that the headphones wake up, because
  Claude is generating, and presumably it's about to start outputting text.
- can we have Claude start speaking while it's still generating?

[] and … indicate claude edits
