-- PR numbers ("#123", "owner/repo#123", "…/pull/123"): found in text, drawn in
-- agent chats as nitpick's banners so a PR an agent mentions has the colour it
-- has in the review queue and its PR buffer, and opened from under the cursor,
-- in the browser (gx) or as nitpick's PR buffer (gd).

local M = {}

local ns = vim.api.nvim_create_namespace("pr_banners")

-- Over render-markdown's own colours for the text around a number.
local PRIORITY = 10000

local FILETYPES = { AgenticChat = true }

---@class pr_numbers.Repo
---@field owner string
---@field name string

---@alias pr_numbers.Match { [1]: integer, [2]: integer, [3]: integer, [4]: pr_numbers.Repo? } 0-based start and end byte, the number, and the repo written with it

-- The ways a PR number is written, each giving where its number starts, the
-- digits and where it ends, whether it counts (`ok`), and the repo written with
-- it (`repo`), all given the text before the number.
local FORMS = {
  {
    -- "#123", or GitHub's "owner/repo#123"; not an HTML entity's "&#123".
    pattern = "()#(%d+)()",
    ok = function(before)
      return before:sub(-1) ~= "&"
    end,
    repo = function(before)
      local owner, name = before:match("([%w_.-]+)/([%w_.-]+)$")
      return owner and { owner = owner, name = name } or nil
    end,
  },
  {
    -- A PR's URL: its number alone.
    pattern = "/pull/()(%d+)()",
    ok = function()
      return true
    end,
    repo = function(before)
      local owner, name = before:match("github%.com/([^/%s]+)/([^/%s]+)/pull/$")
      return owner and { owner = owner, name = name } or nil
    end,
  },
}

--- The PR numbers in `line`, in order: 1-6 digits, no leading zero, not running
--- on into a word.
---@param line string
---@return pr_numbers.Match[]
function M.matches(line)
  local out = {}
  for _, form in ipairs(FORMS) do
    for from, digits, to in line:gmatch(form.pattern) do
      local before = line:sub(1, from - 1)
      if #digits <= 6 and digits:sub(1, 1) ~= "0" and not line:sub(to, to):match("[%w_]") and form.ok(before) then
        out[#out + 1] = { from - 1, to - 1, tonumber(digits), form.repo(before) }
      end
    end
  end
  table.sort(out, function(a, b)
    return a[1] < b[1]
  end)
  return out
end

--- The PR number at byte `col` (0-based) of `line`, if any.
---@param line string
---@param col integer
---@return pr_numbers.Match?
function M.at(line, col)
  for _, m in ipairs(M.matches(line)) do
    if col >= m[1] and col < m[2] then
      return m
    end
  end
end

--- The PR number under the cursor, if any.
---@return pr_numbers.Match?
function M.under_cursor()
  return M.at(vim.api.nvim_get_current_line(), vim.api.nvim_win_get_cursor(0)[2])
end

--- The PR `match` names, to `cb`: in the repo written with it, else in the repo
--- `root` is a checkout of, as `lookup` finds it (nitpick's by default).
---@param match pr_numbers.Match
---@param root string
---@param cb fun(ref: nitpick.PrRef?)
---@param lookup? fun(root: string, number: integer, done: fun(ref: nitpick.PrRef?))
function M.resolve(match, root, cb, lookup)
  if match[4] then
    return cb({ owner = match[4].owner, name = match[4].name, number = match[3] })
  end
  lookup = lookup
    or function(dir, number, done)
      require("nitpick.async").run(function()
        local ref = require("nitpick.pr").ref_for(dir, number)
        vim.schedule(function()
          done(ref)
        end)
      end)
    end
  lookup(root, match[3], cb)
end

--- Open the PR `match` names in the browser (gx).
---@param match pr_numbers.Match
---@param root string the workspace, whose repo a bare number is in
function M.browse(match, root)
  M.resolve(match, root, function(ref)
    if not ref then
      return vim.notify(("#%d: not in a GitHub repo"):format(match[3]), vim.log.levels.WARN)
    end
    vim.ui.open(("https://github.com/%s/%s/pull/%d"):format(ref.owner, ref.name, ref.number))
  end)
end

--- Open the PR `match` names as nitpick's PR buffer, in the main window (gd).
---@param match pr_numbers.Match
---@param root string the workspace, whose repo a bare number is in
function M.open(match, root)
  M.resolve(match, root, function(ref)
    if not ref then
      return vim.notify(("#%d: not in a GitHub repo"):format(match[3]), vim.log.levels.WARN)
    end
    require("config.windows").open(require("nitpick.pr_buffer").uri(ref))
  end)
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
