-- Markdown formatted by the real conform and rumdl under this config's formatter
-- spec, with this repo's rumdl user config.

local assert = require("luassert")

require("tests.helpers.plugins").add("conform.nvim")

-- The repo's .config, where home-manager links rumdl/rumdl.toml from.
local repo_config_dir = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")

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

local function assert_fits(width, lines)
  for _, line in ipairs(lines) do
    assert.is_true(#line <= width, line)
  end
end

describe("formatting markdown", function()
  local saved_config_home

  before_each(function()
    saved_config_home = vim.env.XDG_CONFIG_HOME
    vim.env.XDG_CONFIG_HOME = repo_config_dir
    require("conform").setup(require("plugins.conform")[1].opts)
  end)

  after_each(function()
    vim.env.XDG_CONFIG_HOME = saved_config_home
    vim.cmd("%bwipeout!")
  end)

  it("wraps prose at 80 columns outside any rumdl project", function()
    local root = make_tree({ ["notes.md"] = { long_line } })
    local lines = format(root .. "/notes.md")
    assert.equals(2, #lines)
    assert_fits(80, lines)
  end)

  it("refills a paragraph whose lines break short", function()
    local root = make_tree({ ["notes.md"] = { "Short", "lines", "join", "up." } })
    assert.same({ "Short lines join up." }, format(root .. "/notes.md"))
  end)

  it("leaves code blocks and tables unwrapped", function()
    local fence = { "```sh", "echo " .. long_line, "```" }
    local tbl = { "| a | b |", "| - | - |", "| " .. long_line .. " | x |" }
    local root = make_tree({ ["notes.md"] = vim.list_extend(vim.list_extend({}, fence), { "", unpack(tbl) }) })
    local lines = format(root .. "/notes.md")
    assert.same(fence, vim.list_slice(lines, 1, 3))
    assert.same(tbl[3], lines[7])
  end)

  it("follows a project's rumdl config over the user config", function()
    local root = make_tree({
      [".rumdl.toml"] = { "[MD013]", "line-length = 60", "reflow = true" },
      ["notes.md"] = { long_line },
    })
    local lines = format(root .. "/notes.md")
    assert.is_true(#lines[1] > 50, lines[1])
    assert_fits(60, lines)
  end)
end)
