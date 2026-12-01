-- PR numbers in agent chats, found for config/pr_numbers.lua to draw as nitpick's banners.

local assert = require("luassert")
local pr_numbers = require("config.pr_numbers")

describe("pr_numbers.matches", function()
  for _, case in ipairs({
    { "PR #123 is up", { { 3, 7, 123 } } },
    { "stacked on #12, then OxIonics/ionics#9483.", { { 11, 14, 12 }, { 36, 41, 9483, { owner = "OxIonics", name = "ionics" } } } },
    { "(#8505)", { { 1, 6, 8505 } } },
    { "a colour #dc2626 or #000001", {} },
    { "an entity &#123; and #7x", {} },
    { "a heading ## 12 and #1234567", {} },
    { "see https://github.com/o/r/pull/9483 now", { { 32, 36, 9483, { owner = "o", name = "r" } } } },
    { "[#12](https://github.com/o/r/pull/12/files)", { { 1, 4, 12 }, { 34, 36, 12, { owner = "o", name = "r" } } } },
    { "not /pulls/12 or /pull/12a", {} },
  }) do
    it(("finds %d PR number(s) in %q"):format(#case[2], case[1]), function()
      assert.same(case[2], pr_numbers.matches(case[1]))
    end)
  end
end)

describe("pr_numbers.setup", function()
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
    pr_numbers.setup()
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

describe("pr_numbers.at / resolve", function()
  it("finds the PR number under a column, and none off one", function()
    local line = "see o/r#12 and #7"
    assert.same({ 7, 10, 12, { owner = "o", name = "r" } }, pr_numbers.at(line, 8))
    assert.same({ 15, 17, 7 }, pr_numbers.at(line, 16))
    assert.is_nil(pr_numbers.at(line, 2))
  end)

  it("names the PR in the repo written with its number, without looking one up", function()
    local got
    pr_numbers.resolve({ 0, 4, 12, { owner = "o", name = "r" } }, "/repo", function(ref)
      got = ref
    end, function()
      error("looked up a repo it was given")
    end)
    assert.same({ owner = "o", name = "r", number = 12 }, got)
  end)

  it("looks a bare number up in the repo the workspace is a checkout of", function()
    local asked, got
    pr_numbers.resolve({ 0, 3, 7 }, "/repo", function(ref)
      got = ref
    end, function(root, number, done)
      asked = { root, number }
      done({ owner = "w", name = "s", number = number })
    end)
    assert.same({ "/repo", 7 }, asked)
    assert.same({ owner = "w", name = "s", number = 7 }, got)
  end)
end)

describe("pr_numbers.browse / open", function()
  local saved, opened, edited

  before_each(function()
    saved = { open = vim.ui.open, windows_open = require("config.windows").open, pr_buffer = package.loaded["nitpick.pr_buffer"] }
    opened, edited = nil, nil
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.ui.open = function(path, _)
      opened = path
      return nil, nil
    end
    require("config.windows").open = function(path, _, _)
      edited = path
    end
    package.loaded["nitpick.pr_buffer"] = {
      uri = function(ref)
        return ("nitpick://pr/%s/%s/%d"):format(ref.owner, ref.name, ref.number)
      end,
    }
  end)

  after_each(function()
    vim.ui.open, require("config.windows").open = saved.open, saved.windows_open
    package.loaded["nitpick.pr_buffer"] = saved.pr_buffer
  end)

  local MATCH = { 0, 4, 12, { owner = "o", name = "r" } }

  it("opens the PR in the browser", function()
    pr_numbers.browse(MATCH, "/repo")
    assert.equals("https://github.com/o/r/pull/12", opened)
  end)

  it("opens the PR as nitpick's PR buffer in the main window", function()
    pr_numbers.open(MATCH, "/repo")
    assert.equals("nitpick://pr/o/r/12", edited)
  end)
end)
