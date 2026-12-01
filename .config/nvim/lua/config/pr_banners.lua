-- PR numbers ("#123") in agent chats drawn as nitpick's banners, so a PR an agent
-- mentions has the colour it has in the review queue and its PR buffer. Drawn as
-- each line is, so a reply still streaming in is coloured as it arrives.

local M = {}

local ns = vim.api.nvim_create_namespace("pr_banners")

-- Over render-markdown's own colours for the text around a number.
local PRIORITY = 10000

local FILETYPES = { AgenticChat = true }

-- The ways a PR number is written, each giving where its banner starts, the
-- digits and where it ends: "#123" (not an HTML entity's "&#123"), and a PR's
-- URL ("…/pull/123"), whose number alone is drawn.
local FORMS = {
  {
    pattern = "()#(%d+)()",
    ok = function(line, from)
      return line:sub(from - 1, from - 1) ~= "&"
    end,
  },
  {
    pattern = "/pull/()(%d+)()",
    ok = function()
      return true
    end,
  },
}

--- The PR numbers in `line`, in order: 1-6 digits, no leading zero, not running
--- on into a word.
---@param line string
---@return { [1]: integer, [2]: integer, [3]: integer }[] 0-based start and end byte, and the number
function M.matches(line)
  local out = {}
  for _, form in ipairs(FORMS) do
    for from, digits, to in line:gmatch(form.pattern) do
      if
        #digits <= 6
        and digits:sub(1, 1) ~= "0"
        and not line:sub(to, to):match("[%w_]")
        and form.ok(line, from)
      then
        out[#out + 1] = { from - 1, to - 1, tonumber(digits) }
      end
    end
  end
  table.sort(out, function(a, b)
    return a[1] < b[1]
  end)
  return out
end

--- Draw the banners in every agent chat, line by line as nvim draws them.
function M.setup()
  vim.api.nvim_set_decoration_provider(ns, {
    on_win = function(_, _, buf)
      return FILETYPES[vim.bo[buf].filetype] == true
    end,
    on_line = function(_, _, buf, row)
      local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
      for _, m in ipairs(M.matches(line)) do
        vim.api.nvim_buf_set_extmark(buf, ns, row, m[1], {
          end_col = m[2],
          hl_group = require("nitpick.pr_colour").hl(m[3]),
          ephemeral = true,
          priority = PRIORITY,
        })
      end
    end,
  })
end

return M
