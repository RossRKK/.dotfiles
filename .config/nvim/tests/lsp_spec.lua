-- The language servers the config enables start on their files, in a child nvim
-- running the full config: a server missing from PATH or lspconfig never attaches.

local assert = require("luassert")
local plugins = require("tests.helpers.plugins")

--- Opens `file` in a child nvim with the full config; returns the clients attached to it.
---@param file string
---@return string[]
local function clients_attached_to(file)
  local env = vim.fn.environ()
  for _, name in ipairs({ "NVIM", "VIM", "VIMRUNTIME" }) do
    env[name] = nil
  end
  local lua = [[
    vim.wait(60000, function() return #vim.lsp.get_clients({ bufnr = 0 }) > 0 end)
    local names = vim.tbl_map(function(c) return c.name end, vim.lsp.get_clients({ bufnr = 0 }))
    io.stdout:write(vim.json.encode(names))
  ]]
  local cmd = { plugins.nvim(), "--headless", file, "-c", "lua " .. lua, "-c", "qa!" }
  local res = vim.system(cmd, { env = env, clear_env = true, text = true }):wait(90000)
  assert.equals(0, res.code, res.stderr)
  return vim.json.decode(res.stdout)
end

describe("language servers", function()
  it("starts roslyn_ls on a .cs file in a project", function()
    local project = vim.fn.tempname()
    vim.fn.mkdir(project, "p")
    vim.fn.writefile({ '<Project Sdk="Microsoft.NET.Sdk"></Project>' }, project .. "/Greeter.csproj")
    local file = project .. "/Greeter.cs"
    vim.fn.writefile({ "class Greeter {}" }, file)
    local clients = clients_attached_to(file)
    vim.fn.delete(project, "rf")
    assert.same({ "roslyn_ls" }, clients)
  end)
end)
