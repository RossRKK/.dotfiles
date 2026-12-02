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

describe("pr_numbers.pills, drawn by the real render-markdown under this config", function()
  require("tests.helpers.plugins").add("render-markdown.nvim", "nitpick.nvim")
  local colour = require("nitpick.pr_colour")
  local buf, sorted

  local LINES = {
    "fixed in #12, not `#13`",
    "see [#14](https://github.com/o/r/pull/14)",
    "| #15 | o/r#16 |",
    "| --- | --- |",
    "",
  }

  --- What render-markdown draws for PR numbers: { row, col, what } for each highlight (its end
  --- col and group) and cap (its glyph and group).
  local function pills()
    local drawn = {}
    for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })) do
      local row, col, d = mark[2], mark[3], mark[4]
      if d.hl_group and d.hl_group:match("^NitpickPrBanner") then
        drawn[#drawn + 1] = { row, col, { d.end_col, d.hl_group } }
      elseif d.virt_text and d.virt_text[1][2]:match("^NitpickPrCap") then
        drawn[#drawn + 1] = { row, col, d.virt_text[1] }
      end
    end
    return sorted(drawn)
  end

  --- `marks` in one order however they were drawn, to compare as a set.
  function sorted(marks)
    table.sort(marks, function(a, b)
      return vim.inspect(a) < vim.inspect(b)
    end)
    return marks
  end

  local function render()
    require("render-markdown").render({ buf = buf, force = true })
    vim.wait(1000, function()
      return #pills() > 0
    end)
  end

  before_each(function()
    vim.cmd("runtime! plugin/render-markdown.lua")
    require("render-markdown").setup(require("plugins.render-markdown")[1].opts)
    buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_win_set_buf(0, buf)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, LINES)
    vim.api.nvim_win_set_cursor(0, { #LINES, 0 })
    vim.bo[buf].filetype = "markdown"
    vim.treesitter.start(buf, "markdown")
    render()
  end)

  after_each(function()
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  --- PR `number` at `row`, `from`..`to` as a pill: its colour over the number, a cap either side.
  local function pill(row, from, to, number)
    local cap = colour.cap_hl(number)
    return {
      { row, from, { colour.CAPS[1], cap } },
      { row, from, { to, colour.hl(number) } },
      { row, to, { colour.CAPS[2], cap } },
    }
  end

  it("draws each PR number in text, a link's text and a table cell as a pill; none in code or a link's URL", function()
    local want = {}
    for _, p in ipairs({ pill(0, 9, 12, 12), pill(1, 5, 8, 14), pill(2, 2, 5, 15), pill(2, 11, 14, 16) }) do
      vim.list_extend(want, p)
    end
    assert.same(sorted(want), pills())
  end)

  it("drops the caps on the cursor's line, keeping its colour", function()
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    vim.cmd.doautocmd("CursorMoved")
    local function on_first()
      return vim.tbl_filter(function(p)
        return p[1] == 0
      end, pills())
    end
    vim.wait(1000, function()
      return #on_first() == 1
    end)
    assert.same({ { 0, 9, { 12, colour.hl(12) } } }, on_first())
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
