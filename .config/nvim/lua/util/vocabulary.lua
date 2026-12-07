-- Spelling context for speech transcription. Whisper reads its prompt as text that came
-- before, so a name or identifier listed there is spelled that way when it is heard.

local M = {}

local is_identifier -- defined below its caller

--- `names` first, then the identifiers in `lines` from the last line back, each once,
--- as a comma-separated list of at most `limit` characters.
---@param names string[]
---@param lines string[]
---@param limit integer whisper reads a prompt of at most 224 tokens
---@return string
function M.from(names, lines, limit)
  local words, seen, length = {}, {}, 0
  local function add(word)
    if seen[word] or length + #word + 2 > limit then
      return
    end
    seen[word] = true
    words[#words + 1] = word
    length = length + #word + 2
  end
  for _, name in ipairs(names) do
    add(name)
  end
  for i = #lines, 1, -1 do
    local found = {}
    for token in lines[i]:gmatch("[%w_%.%-/]+") do
      token = token:gsub("^[%.%-/]+", ""):gsub("[%.%-/]+$", "")
      if is_identifier(token) then
        found[#found + 1] = token
      end
    end
    for j = #found, 1, -1 do
      add(found[j])
    end
  end
  return table.concat(words, ", ")
end

--- Whether `token` is spelled as code is rather than as English: snake_case, camelCase,
--- a file name, a path or a kebab-case name.
---@param token string
---@return boolean
function is_identifier(token)
  return token:find("%a[_%-]%a") ~= nil
    or token:find("%l%u") ~= nil
    or token:find("%a%.%a") ~= nil
    or token:find("%w/%w") ~= nil
end

return M
