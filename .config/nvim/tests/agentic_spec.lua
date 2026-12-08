-- plugins/agentic.lua: the chat's buffers as agentic builds them under this
-- config's opts. Runs agentic.nvim as installed, its setup() given the spec's opts.

local assert = require("luassert")

require("tests.helpers.plugins").add("agentic.nvim")

--- The lhs of every normal-mode mapping in `buf`.
local function normal_keys(buf)
  return vim.tbl_map(function(map)
    return map.lhs
  end, vim.api.nvim_buf_get_keymap(buf, "n"))
end

describe("agentic chat buffers", function()
  local widget

  before_each(function()
    require("agentic").setup(require("plugins.agentic")[1].opts)
    widget = require("agentic.ui.chat_widget"):new(function()
      return true
    end)
  end)

  after_each(function()
    widget:destroy()
  end)

  -- Hosted in a fishmonger tab, agentic's close tore the prompt away from the chat.
  it("leave q unbound in every panel", function()
    for name, buf in pairs(widget.buf_nrs) do
      assert.is_false(vim.tbl_contains(normal_keys(buf), "q"), name .. " maps q")
    end
  end)

  it("keep agentic's other widget keys", function()
    assert.is_true(vim.tbl_contains(normal_keys(widget.buf_nrs.input), "<CR>"))
  end)

  -- A preselected item was taken by Enter, so each menu needed an Esc to keep the typed text.
  it("open the prompt's completion menus with nothing selected", function()
    local input = widget.buf_nrs.input
    require("agentic.acp.slash_commands").setup_completion(input)
    assert.are.equal("menu,menuone,noselect,popup,fuzzy", vim.bo[input].completeopt)
  end)
end)

describe("agentic chat windows", function()
  local widget, owner

  --- `win`'s showbreak as drawn: its local value, else the global one.
  local function showbreak(win)
    return vim.api.nvim_get_option_value("showbreak", { win = win })
  end

  before_each(function()
    pcall(vim.cmd, "only!")
    vim.o.showbreak = "↪ "
    owner = vim.api.nvim_create_buf(false, true)
    require("agentic").setup(require("plugins.agentic")[1].opts)
    widget = require("agentic.ui.chat_widget"):new(function()
      return true
    end)
  end)

  after_each(function()
    widget:destroy()
  end)

  it("title the prompt with a bar as wide as its window, its text at the left", function()
    widget:show({ focus_prompt = false })
    -- agentic draws its titles on the next tick.
    vim.wait(1000, function()
      return vim.wo[widget.win_nrs.input].winbar ~= ""
    end)
    local winbar = vim.wo[widget.win_nrs.input].winbar
    assert.is_truthy(winbar:find("^%%#Normal#%%#[%w]+# "), winbar)
    assert.is_truthy(winbar:find("%%=$"), winbar)
  end)

  it("draw no wrap marker in agentic's own windows", function()
    widget:show({ focus_prompt = false })
    for name, win in pairs(widget.win_nrs) do
      assert.are.equal("NONE", showbreak(win), name)
    end
  end)

  it("draw no wrap marker in a host window, and leave its other buffers the global one", function()
    local host = vim.api.nvim_open_win(owner, false, { split = "right", win = -1 })
    widget:show({ win = host, focus_prompt = false })
    assert.are.equal("NONE", showbreak(host))
    assert.are.equal("NONE", showbreak(widget.win_nrs.input))

    -- As fishmonger switches tabs: the chat told it is leaving, then another tab's buffer into the window.
    widget:hide()
    vim.api.nvim_win_set_buf(host, vim.api.nvim_create_buf(false, true))
    assert.are.equal("↪ ", showbreak(host))
    vim.api.nvim_win_set_buf(host, owner)
    assert.are.equal("↪ ", showbreak(host))
  end)
end)

-- Agent chats render as markdown, where a thinking mark starting a block construct took the thought over.
describe("a thinking block in an agent chat", function()
  it("starts with a mark markdown reads as text, not a quote", function()
    require("agentic").setup(require("plugins.agentic")[1].opts)
    local buf = vim.api.nvim_create_buf(false, true)
    local writer = require("agentic.ui.message_writer"):new(buf)
    writer:write_message_chunk({
      sessionUpdate = "agent_thought_chunk",
      content = { type = "text", text = "Weighing it up." },
    })
    local tree = vim.treesitter.get_string_parser(table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"), "markdown"):parse()[1]
    local quotes = vim.treesitter.query.parse("markdown", "(block_quote) @quote")
    assert.is_nil(quotes:iter_captures(tree:root(), 0)(), table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"))
    vim.api.nvim_buf_delete(buf, { force = true })
  end)
end)

describe("agentic's hooks under this config", function()
  local calls
  before_each(function()
    calls = {}
    package.loaded["config.voice"] = setmetatable({}, {
      __index = function(_, name)
        return function(...)
          calls[#calls + 1] = { name, ... }
        end
      end,
    })
  end)
  after_each(function()
    package.loaded["config.voice"] = nil
  end)

  local hooks = require("plugins.agentic")[1].opts.hooks

  it("give voice mode the text of the agent's reply, not its thoughts or tool calls, which end the text so far", function()
    local function update(kind, content)
      hooks.on_session_update({ session_key = 3, update = { sessionUpdate = kind, content = content } })
    end
    update("agent_message_chunk", { type = "text", text = "Done." })
    update("agent_thought_chunk", { type = "text", text = "Hmm." })
    update("tool_call", nil)

    assert.same({ { "reply", 3, "Done." }, { "reply_ended", 3 }, { "reply_ended", 3 } }, calls)
  end)

  it("tell voice mode when a reply ends, a prompt goes and permission is asked", function()
    hooks.on_response_complete({ session_key = 3, success = true })
    hooks.on_prompt_submit({ session_key = 3, prompt = "go" })
    hooks.on_request_permission({ session_key = 3, request = { toolCall = { title = "Bash: make test" } } })

    assert.same(
      { { "reply_ended", 3 }, { "prompted", 3 }, { "permission_asked", 3, "Bash: make test" } },
      calls
    )
  end)
end)

describe("agentic sub-agent colours", function()
  local agents

  before_each(function()
    agents = vim.fn.tempname()
    vim.fn.mkdir(agents, "p")
    require("config.agent_chat").setup({ claude_agents = { agents } })
    require("agentic").setup(require("plugins.agentic")[1].opts)
  end)

  after_each(function()
    require("config.agent_chat").setup({ claude_agents = { vim.fn.expand("~/.claude/agents") } })
    vim.fn.delete(agents, "rf")
  end)

  it("take the colour the agent's definition declares", function()
    vim.fn.writefile({ "---", "name: reviewer", "color: green", "---" }, agents .. "/reviewer.md")
    assert.equals("green", require("agentic.config").subagent_color("reviewer"))
  end)

  it("leave an agent without a definition to agentic's own colour", function()
    assert.is_nil(require("agentic.config").subagent_color("general-purpose"))
  end)
end)
