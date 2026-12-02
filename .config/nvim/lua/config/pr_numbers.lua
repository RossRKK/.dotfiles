-- PR numbers ("#123", "owner/repo#123", "…/pull/123"): found in text, drawn in
-- rendered markdown as nitpick's pills so a PR has the colour it has in the
-- review queue and its PR buffer, and opened from under the cursor, in the
-- browser (gx) or as nitpick's PR buffer (gd).

local M = {}

local skipped_ranges -- defined below its caller

-- Over render-markdown's own colours for the text around a number.
local PRIORITY = 10000

-- Code is rarely a PR number, and a link's destination is concealed, where a cap would still draw.
local SKIP = "[(code_span) (link_destination)] @skip"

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

--- render-markdown's handler for inline text, beside its own: each PR number in
--- its colour between caps, the caps hidden on the cursor's line so the cursor
--- moves over the number as written.
---@type render.md.Handler
M.pills = {
  extends = true,
  parse = function(ctx)
    local colour = require("nitpick.pr_colour")
    local skips = skipped_ranges(ctx.root, ctx.buf)
    local first, first_col, last, last_col = ctx.root:range()
    local marks = {} ---@type render.md.Mark[]
    for row, line in ipairs(vim.api.nvim_buf_get_lines(ctx.buf, first, last + 1, false)) do
      row = first + row - 1
      local from, to = row == first and first_col or 0, row == last and last_col or #line
      for _, m in ipairs(M.matches(line)) do
        if m[1] >= from and m[2] <= to and not skips(row, m[1]) then
          local cap = colour.cap_hl(m[3])
          vim.list_extend(marks, {
            { conceal = false, start_row = row, start_col = m[1], opts = { end_col = m[2], hl_group = colour.hl(m[3]), priority = PRIORITY } },
            { conceal = true, start_row = row, start_col = m[1], opts = { virt_text = { { colour.CAPS[1], cap } }, virt_text_pos = "inline" } },
            { conceal = true, start_row = row, start_col = m[2], opts = { virt_text = { { colour.CAPS[2], cap } }, virt_text_pos = "inline" } },
          })
        end
      end
    end
    return marks
  end,
}

--- Whether a (0-based) row and column of `root`'s text is in code or a link's destination.
---@param root TSNode
---@param buf integer
---@return fun(row: integer, col: integer): boolean
function skipped_ranges(root, buf)
  local nodes = {} ---@type TSNode[]
  for _, node in vim.treesitter.query.parse("markdown_inline", SKIP):iter_captures(root, buf) do
    nodes[#nodes + 1] = node
  end
  return function(row, col)
    return vim.iter(nodes):any(function(node)
      return vim.treesitter.node_contains(node, { row, col, row, col + 1 })
    end)
  end
end

return M
