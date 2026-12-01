-- PR numbers in agent chats, found for config/pr_banners.lua to draw as nitpick's banners.

local assert = require("luassert")
local pr_banners = require("config.pr_banners")

describe("pr_banners.matches", function()
  for _, case in ipairs({
    { "PR #123 is up", { { 3, 7, 123 } } },
    { "stacked on #12, then OxIonics/ionics#9483.", { { 11, 14, 12 }, { 36, 41, 9483 } } },
    { "(#8505)", { { 1, 6, 8505 } } },
    { "a colour #dc2626 or #000001", {} },
    { "an entity &#123; and #7x", {} },
    { "a heading ## 12 and #1234567", {} },
    { "see https://github.com/o/r/pull/9483 now", { { 32, 36, 9483 } } },
    { "[#12](https://github.com/o/r/pull/12/files)", { { 1, 4, 12 }, { 34, 36, 12 } } },
    { "not /pulls/12 or /pull/12a", {} },
  }) do
    it(("finds %d PR number(s) in %q"):format(#case[2], case[1]), function()
      assert.same(case[2], pr_banners.matches(case[1]))
    end)
  end
end)

describe("pr_banners.setup", function()
  local saved, drawn

  before_each(function()
    saved = { set_extmark = vim.api.nvim_buf_set_extmark, colour = package.loaded["nitpick.pr_colour"] }
    package.loaded["nitpick.pr_colour"] = {
      hl = function(n)
        return "Banner" .. n
      end,
    }
    drawn = {}
    local ns = vim.api.nvim_create_namespace("pr_banners")
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.api.nvim_buf_set_extmark = function(buf, space, row, col, opts)
      if space == ns then
        drawn[#drawn + 1] = { row, col, opts.end_col, opts.hl_group }
      end
      return saved.set_extmark(buf, space, row, col, opts)
    end
    pr_banners.setup()
  end)

  after_each(function()
    vim.api.nvim_buf_set_extmark = saved.set_extmark
    package.loaded["nitpick.pr_colour"] = saved.colour
  end)

  local function show(filetype, lines)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].filetype = filetype
    vim.api.nvim_win_set_buf(0, buf)
    vim.cmd("redraw!")
    vim.api.nvim_buf_delete(buf, { force = true })
  end

  it("draws each PR number in an agent chat in its banner colour, as nvim draws the line", function()
    show("AgenticChat", { "fixed in #12", "https://github.com/o/r/pull/9483" })
    assert.same({ { 0, 9, 12, "Banner12" }, { 1, 28, 32, "Banner9483" } }, drawn)
  end)

  it("leaves every other buffer alone", function()
    show("markdown", { "fixed in #12" })
    assert.same({}, drawn)
  end)
end)
