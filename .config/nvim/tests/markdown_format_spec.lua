-- Markdown formatted by the real conform and prettier under this config's formatter spec.

local assert = require("luassert")

require("tests.helpers.plugins").add("conform.nvim")

local long_line = "This line of prose runs well past the eighty column limit, so formatting it must wrap it onto two lines."

-- Writes `files` (path relative to a new temp dir -> lines) and returns that dir.
local function make_tree(files)
  local root = vim.fn.tempname()
  vim.fn.mkdir(root, "p")
  for path, lines in pairs(files) do
    vim.fn.writefile(lines, root .. "/" .. path)
  end
  return root
end

-- Formats `file` with <leader>cf's call and returns the buffer's lines.
local function format(file)
  vim.cmd.edit(file)
  require("conform").format({ timeout_ms = 10000, lsp_format = "fallback" })
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

describe("formatting markdown", function()
  before_each(function()
    require("conform").setup(require("plugins.conform")[1].opts)
  end)

  after_each(function()
    vim.cmd("%bwipeout!")
  end)

  it("wraps prose at 80 columns outside any prettier project", function()
    local root = make_tree({ ["notes.md"] = { long_line } })
    for _, line in ipairs(format(root .. "/notes.md")) do
      assert.is_true(#line <= 80, line)
    end
  end)

  it("wraps prose at 80 columns in a project whose prettier config leaves prose alone", function()
    local root = make_tree({ [".prettierrc"] = { '{ "tabWidth": 4 }' }, ["notes.md"] = { long_line } })
    local lines = format(root .. "/notes.md")
    assert.equals(2, #lines)
    for _, line in ipairs(lines) do
      assert.is_true(#line <= 80, line)
    end
  end)

  it("keeps the project's other prettier options", function()
    local root = make_tree({ [".prettierrc"] = { '{ "tabWidth": 4 }' }, ["notes.md"] = { "- item", "  - nested" } })
    assert.same({ "- item", "    - nested" }, format(root .. "/notes.md"))
  end)
end)
