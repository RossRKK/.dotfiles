-- util.claude_agents: the colour an agent type declares in Claude Code's agent definitions.

local assert = require("luassert")
local claude_agents = require("util.claude_agents")

describe("claude_agents.colour", function()
  local user, project

  local function define(dir, file, lines)
    vim.fn.mkdir(vim.fs.dirname(dir .. "/" .. file), "p")
    vim.fn.writefile(lines, dir .. "/" .. file)
  end

  before_each(function()
    user = vim.fn.tempname()
    project = vim.fn.tempname()
    vim.fn.mkdir(user, "p")
    vim.fn.mkdir(project, "p")
  end)

  after_each(function()
    vim.fn.delete(user, "rf")
    vim.fn.delete(project, "rf")
  end)

  it("reads the colour the named agent declares", function()
    define(user, "reviewer.md", { "---", "name: reviewer", "description: Reviews: carefully", "color: green", "---", "color: red" })
    assert.equals("green", claude_agents.colour({ user }, "reviewer"))
  end)

  -- Claude identifies an agent by its frontmatter name, in any subdirectory, not by its file name.
  it("finds the agent by its name, in a subdirectory and under another file name", function()
    define(user, "review/quality.md", { "---", "name: reviewer", "color: blue", "---" })
    assert.equals("blue", claude_agents.colour({ user }, "reviewer"))
  end)

  it("takes the first directory that defines the agent", function()
    define(project, "reviewer.md", { "---", "name: reviewer", "color: pink", "---" })
    define(user, "reviewer.md", { "---", "name: reviewer", "color: green", "---" })
    assert.equals("pink", claude_agents.colour({ project, user }, "reviewer"))
  end)

  it("has none for an agent without a colour, an unknown agent or a missing directory", function()
    define(user, "plain.md", { "---", "name: plain", "---" })
    assert.is_nil(claude_agents.colour({ user }, "plain"))
    assert.is_nil(claude_agents.colour({ user }, "general-purpose"))
    assert.is_nil(claude_agents.colour({ user .. "/missing" }, "plain"))
  end)

  it("reads quoted values, a value's trailing comment and CRLF line ends as YAML does", function()
    define(user, "quoted.md", { '---\r', 'name: "quoted"\r', "color: 'pink'\r", "---\r" })
    define(user, "commented.md", { "---", "name: commented", "color: green # as in the TUI", "---" })
    assert.equals("pink", claude_agents.colour({ user }, "quoted"))
    assert.equals("green", claude_agents.colour({ user }, "commented"))
  end)

  -- A long description can push the closing --- far down the file.
  it("reads frontmatter however long", function()
    local lines = { "---", "name: wordy", "description: |" }
    for i = 1, 100 do
      lines[#lines + 1] = "  line " .. i
    end
    vim.list_extend(lines, { "color: orange", "---" })
    define(user, "wordy.md", lines)
    assert.equals("orange", claude_agents.colour({ user }, "wordy"))
  end)

  it("ignores a file without frontmatter or with an unclosed one", function()
    define(user, "notes.md", { "name: reviewer", "color: red" })
    define(user, "open.md", { "---", "name: reviewer", "color: red" })
    assert.is_nil(claude_agents.colour({ user }, "reviewer"))
  end)
end)
