-- util.pronunciation: words the voice says badly, respelled before it says them.

local assert = require("luassert")
local pronunciation = require("util.pronunciation")

describe("pronunciation", function()
  it("respells known words whole, keeping a plural and the punctuation around them", function()
    assert.equals(
      "Bump nix packages, then check the shahs (and the jason).",
      pronunciation.respell("Bump nixpkgs, then check the SHAs (and the JSON).")
    )
  end)

  it("leaves other words, words containing one, and other cases alone", function()
    assert.equals("Shall we sharpen the sha?", pronunciation.respell("Shall we sharpen the sha?"))
    assert.equals("nixpkgsfoo", pronunciation.respell("nixpkgsfoo"))
  end)
end)
