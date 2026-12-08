-- The prose of a streaming markdown reply, sentence by sentence, for reading aloud: code
-- blocks, git SHAs and tables left out, markdown's marks taken off, words joined by _, - or /
-- said apart, each sentence as soon as it ends.

local M = {}

---@class narration.Narration
---@field private line string the line being streamed
---@field private spoken integer how much of it has been said
---@field private in_code boolean inside a fenced code block
local Narration = {}
Narration.__index = Narration

local clean, is_fence, is_prose, sentence_end, without_sha -- defined below their callers

---@return narration.Narration
function M.new()
  return setmetatable({ line = "", spoken = 0, in_code = false }, Narration)
end

--- Take the next piece of the reply; returns the sentences it completed.
---@param chunk string
---@return string[]
function Narration:push(chunk)
  local sentences = {}
  self.line = self.line .. chunk
  local newline = self.line:find("\n", 1, true)
  while newline do
    self:end_line(self.line:sub(1, newline - 1), sentences)
    self.line = self.line:sub(newline + 1)
    newline = self.line:find("\n", 1, true)
  end
  -- A sentence ends at its stop and the space after it; the line may still turn out to be code.
  if not self.in_code and is_prose(self.line) then
    local ended = sentence_end(self.line)
    if ended and ended > self.spoken then
      self:say(self.line:sub(self.spoken + 1, ended), sentences)
      self.spoken = ended
    end
  end
  return sentences
end

--- The reply has ended: whatever of it is left unsaid.
---@return string[]
function Narration:finish()
  local sentences = {}
  self:end_line(self.line, sentences)
  self.line, self.in_code = "", false
  return sentences
end

---@private
function Narration:end_line(line, sentences)
  if is_fence(line) then
    self.in_code = not self.in_code
  elseif not self.in_code and is_prose(line) then
    self:say(line:sub(self.spoken + 1), sentences)
  end
  self.spoken = 0
end

---@private
function Narration:say(text, sentences)
  local said = clean(text)
  if said:find("%a") then
    sentences[#sentences + 1] = said
  end
end

---@param line string
---@return boolean
function is_fence(line)
  return line:match("^%s*```") ~= nil or line:match("^%s*~~~") ~= nil
end

--- Whether `line` may be read out: not a table row, nor what could still become a fence.
---@param line string
---@return boolean
function is_prose(line)
  return not line:match("^%s*|") and not line:match("^%s*`?`?$") and not line:match("^%s*~")
end

--- Where the last whole sentence in `line` ends, outside inline code; nil when none has.
---@param line string
---@return integer?
function sentence_end(line)
  local last
  for stop in line:gmatch("()[%.!?:]%s") do
    local _, ticks = line:sub(1, stop):gsub("`", "")
    if ticks % 2 == 0 then
      last = stop
    end
  end
  return last
end

--- `word` unless it looks like a git SHA: 7 to 40 hex digits, letters and numbers both.
---@param word string
---@return string
function without_sha(word)
  local sha = #word >= 7 and #word <= 40 and word:find("%d") and word:find("%a")
  return sha and "" or word
end

--- `text` without markdown's marks, as it would be read.
---@param text string
---@return string
function clean(text)
  return vim.trim((
    text
      :gsub("^%s*#+%s+", "")
      :gsub("^%s*>%s?", "")
      :gsub("^%s*[-*+]%s+", "")
      :gsub("^%s*%d+[.)]%s+", "")
      :gsub("!?%[([^%]]*)%]%b()", "%1")
      :gsub("https?://%S*[%w/]", "a link")
      :gsub("%f[%w]%x+%f[%W]", without_sha)
      -- Joined words are said apart: move_creatures, rkk/bepinex-plugin.
      :gsub("(%w)[_/%-]+", "%1 ")
      :gsub("%(%s*%)", "")
      :gsub("[*_`]+", "")
      :gsub("%s+", " ")
      :gsub(" ([%.,;:!?])", "%1")
  ))
end

return M
