-- Respellings for words Piper says badly, applied to what is read aloud: Piper guesses
-- an unknown word letter by letter, or spells out an acronym said as a word.

local M = {}

-- Matched whole and case as written, an "s" after them kept as a plural.
local respellings = {
  nixpkgs = "nix packages",
  NixOS = "nix O S",
  nvim = "neovim",
  SHA = "shah",
  JSON = "jason",
  YAML = "yammel",
  stdin = "standard in",
  stdout = "standard out",
  stderr = "standard error",
  sudo = "sue doo",
  kubectl = "cube control",
  Lua = "loo-ah",
}

--- `text` with each word Piper says badly respelled as it should sound.
---@param text string
---@return string
function M.respell(text)
  return (
    text:gsub("%f[%w][%w]+%f[%W]", function(word)
      local plural = word:match("^(.-)s$")
      return respellings[word] or (plural and respellings[plural] and (respellings[plural] .. "s")) or word
    end)
  )
end

return M
