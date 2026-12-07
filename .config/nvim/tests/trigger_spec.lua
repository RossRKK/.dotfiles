-- util.trigger: what is said to Claude, found in an utterance.

local assert = require("luassert")
local trigger = require("util.trigger")

describe("trigger", function()
  it("takes what follows the trigger word, without its punctuation", function()
    assert.equals("add 3 goblins to the map.", trigger.after("Claude: add 3 goblins to the map."))
    assert.equals("roll initiative", trigger.after("claude, roll initiative"))
    assert.equals("Open the door", trigger.after("Claud. Open the door"))
  end)

  it("finds it after narration, from its first mention", function()
    assert.equals(
      "add three goblins, then tell Claude Two",
      trigger.after("The door slides open. Claude, add three goblins, then tell Claude Two")
    )
  end)

  it("is nil when the trigger word isn't said, is only part of a word, or nothing follows it", function()
    assert.is_nil(trigger.after("The goblins charge."))
    assert.is_nil(trigger.after("Claudette waves."))
    assert.is_nil(trigger.after("Thanks, Claude."))
  end)
end)
