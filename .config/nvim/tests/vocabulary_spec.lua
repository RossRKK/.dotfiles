-- util.vocabulary: spelling context for whisper from names and a chat's text.

local assert = require("luassert")
local vocabulary = require("util.vocabulary")

describe("vocabulary.from", function()
  it("lists the names, then identifiers from the most recent line back", function()
    local lines = {
      "Look at session_registry and the agentic plugin.",
      "Then edit config/voice.lua, where startJob lives.",
    }
    assert.equals(
      "calm-otter, startJob, config/voice.lua, session_registry",
      vocabulary.from({ "calm-otter" }, lines, 200)
    )
  end)

  it("leaves out English, numbers and the punctuation around a word", function()
    assert.equals("", vocabulary.from({}, { "Run the tests, all 42 of them. (Quickly!)" }, 200))
    assert.equals("agent_chat.lua", vocabulary.from({}, { "(`agent_chat.lua`)." }, 200))
  end)

  it("lists each word once, where it first comes", function()
    assert.equals("fishmonger, my_var", vocabulary.from({ "fishmonger" }, { "my_var my_var fishmonger" }, 200))
  end)

  it("stops at the limit, keeping the names and the most recent words", function()
    local lines = { "old_word", "new_word" }
    assert.equals("calm-otter, new_word", vocabulary.from({ "calm-otter" }, lines, 24))
  end)
end)
