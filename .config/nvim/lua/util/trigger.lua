-- The word that addresses what is said to Claude, as Whisper writes it.

local M = {}

M.word = "Claude"

-- Whisper drops the final "e" now and then.
local spellings = { "claude", "claud" }

--- What `text` says after its first mention of the trigger word, without the punctuation that
--- follows it; nil when it isn't addressed, or says nothing after.
---@param text string
---@return string?
function M.after(text)
  local lower = text:lower()
  local stop
  for _, spelling in ipairs(spellings) do
    local start, finish = lower:find("%f[%a]" .. spelling .. "%f[%A]")
    if start and (not stop or start < stop.start) then
      stop = { start = start, finish = finish }
    end
  end
  if not stop then
    return nil
  end
  local rest = vim.trim((text:sub(stop.finish + 1):gsub("^[%s,:;.!?%-]+", "")))
  return rest ~= "" and rest or nil
end

return M
