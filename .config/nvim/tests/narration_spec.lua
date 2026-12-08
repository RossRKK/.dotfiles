-- util.narration: a streaming markdown reply's prose, sentence by sentence.

local assert = require("luassert")
local narration = require("util.narration")

--- Every sentence `chunks` yields, streamed one after another, then the rest at the end.
local function said(chunks)
  local reader = narration.new()
  local sentences = {}
  for _, chunk in ipairs(chunks) do
    vim.list_extend(sentences, reader:push(chunk))
  end
  return vim.list_extend(sentences, reader:finish())
end

describe("narration", function()
  it("says each sentence as soon as it ends, mid-line", function()
    local reader = narration.new()
    assert.same({}, reader:push("The tests"))
    assert.same({ "The tests pass." }, reader:push(" pass. All"))
    assert.same({}, reader:push(" 42 of them"))
    assert.same({ "All 42 of them" }, reader:finish())
  end)

  it("leaves out fenced code blocks, however they stream in", function()
    assert.same(
      { "Here is the fix:", "That's it." },
      said({ "Here is the fix:\n`", "``lua\nlocal x = 1. y\n", "``", "`\nThat's it." })
    )
  end)

  it("leaves out tables", function()
    assert.same({ "Results:", "All good." }, said({ "Results:\n| a | b |\n|---|---|\n| 1 | 2 |\nAll good." }))
  end)

  it("takes off markdown's marks and reads links by their text", function()
    assert.same(
      { "Done", "Renamed receive in voice.lua.", "See the docs for a link." },
      said({ "## Done\n", "- Renamed **receive** in `voice.lua`.\n", "See [the docs](https://example.com) for https://x.y/z.\n" })
    )
  end)

  it("reads inline code without its backticks, a sentence end inside it not one", function()
    assert.same(
      { "Run make test. Then it, then push with git push.", "Done." },
      said({ "Run `make test", ". Then` it, then push with `git push`. ", "Done." })
    )
  end)

  it("leaves out git SHAs, short or full, but not hex-looking words or numbers", function()
    assert.same(
      { "Fixed in, reverted.", "Added 1234567 rows to the deadbeef table." },
      said({ "Fixed in 15f78e3, reverted (a1d2fd3c11bcb6e8b1a2b3c4d5e6f7a8b9c0d1e2). ", "Added 1234567 rows to the deadbeef table." })
    )
  end)

  it("says words joined by underscores, hyphens or slashes apart", function()
    assert.same(
      { "Call move creatures on rkk bepinex plugin.", "It is done now." },
      said({ "Call `move_creatures` on rkk/bepinex-plugin. ", "It is _done_ now." })
    )
  end)

  it("says nothing for a reply that is only code or punctuation", function()
    assert.same({}, said({ "```\nmake test\n```\n", "---\n" }))
  end)
end)
