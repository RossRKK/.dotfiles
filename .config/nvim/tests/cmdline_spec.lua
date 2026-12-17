-- Drives a child nvim on a pty, since noice draws only with a UI attached.

local assert = require("luassert")

local WIDTH, HEIGHT = 160, 48

local root, job, ch

--- Run `code` in the child with `...`, returning its result.
---@param code string a Lua chunk
local function child(code, ...)
  return vim.fn.rpcrequest(ch, "nvim_exec_lua", code, { ... })
end

--- Type `keys` into the child as a user would.
---@param keys string
local function press(keys)
  vim.fn.rpcrequest(ch, "nvim_input", keys)
end

--- Waits for `code` to return a truthy value in the child, then returns it.
---@param code string
local function eventually(code)
  local result
  vim.wait(5000, function()
    result = child(code)
    -- A nil from the child arrives as vim.NIL, which is truthy.
    return result ~= vim.NIL and result
  end, 20)
  return result
end

local function start()
  local sock, listening = root .. "/nvim.sock", root .. "/listening"
  job = vim.fn.jobstart({
    "env",
    "-u",
    "NVIM",
    "-u",
    "AGENT_WORKTREES",
    "-u",
    "TMUX",
    "-u",
    "VIM",
    "-u",
    "VIMRUNTIME",
    "XDG_STATE_HOME=" .. root .. "/state",
    "CLAUDE_CONFIG_DIR=" .. root .. "/claude",
    -- This checkout's config on the nvim under test (lazy.nvim's nvim ignores it and reads ~/.config/nvim).
    "NVIM_CONFIG_DIR=" .. vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h:h"),
    require("tests.helpers.plugins").nvim(),
    "--listen",
    sock,
    -- The socket file exists from bind(), before listen(); --cmd runs only once the server accepts.
    "--cmd",
    "call writefile([], " .. vim.fn.string(listening) .. ")",
    root .. "/file.txt",
  }, { pty = true, width = WIDTH, height = HEIGHT, cwd = root, env = { TERM = "xterm-256color" } })
  assert.is_true(vim.wait(10000, function()
    return vim.uv.fs_stat(listening) ~= nil
  end, 20))
  ch = vim.fn.sockconnect("pipe", sock, { rpc = true })
  -- _running is noice's own internal flag: recheck it when bumping noice.
  assert.is_true(vim.wait(10000, function()
    return child("return package.loaded['noice'] ~= nil and require('noice.config')._running")
  end, 20))
end

local function start_child()
  root = vim.fs.normalize(vim.fn.resolve(vim.fn.tempname()))
  vim.fn.mkdir(root, "p")
  start()
end

local function stop_child()
  pcall(vim.fn.chanclose, ch)
  pcall(vim.fn.jobstop, job)
  vim.fn.delete(root, "rf")
end

-- The float showing what is typed on the cmdline, as { row, col, width, height }.
local cmdline_popup = [[
  if vim.fn.getcmdtype() ~= ":" or vim.fn.getcmdline() == "" then
    return
  end
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local cfg = vim.api.nvim_win_get_config(win)
    local text = table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false), "\n")
    if cfg.relative ~= "" and text:find(vim.fn.getcmdline(), 1, true) then
      local pos = vim.api.nvim_win_get_position(win)
      return { row = pos[1], col = pos[2], width = cfg.width, height = cfg.height }
    end
  end
]]

describe("the cmdline", function()
  before_each(start_child)
  after_each(stop_child)

  it("opens as a popup in the middle of the screen", function()
    press(":echo")
    local popup = eventually(cmdline_popup)
    assert.is_table(popup)
    local centre_row = popup.row + popup.height / 2
    local centre_col = popup.col + popup.width / 2
    assert.is_true(math.abs(centre_col - WIDTH / 2) < WIDTH / 10, vim.inspect(popup))
    assert.is_true(centre_row > HEIGHT / 5 and centre_row < HEIGHT * 4 / 5, vim.inspect(popup))
  end)

  it("shows completions as you type", function()
    press(":colo")
    assert.is_true(eventually("return vim.fn.wildmenumode() == 1"))
  end)

  it("shows search completions as you type", function()
    child("vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'apple', 'apricot' })")
    press("/ap")
    assert.is_true(eventually("return vim.fn.wildmenumode() == 1"))
  end)

  it("recalls history with <Up> while completions are shown", function()
    child("vim.fn.histadd(':', 'echo \"from history\"')")
    press(":ec")
    assert.is_true(eventually("return vim.fn.wildmenumode() == 1"))
    press("<Up>")
    assert.equals('echo "from history"', eventually("return vim.fn.getcmdline():find('history') and vim.fn.getcmdline()"))
  end)
end)

describe("insert-mode completion", function()
  before_each(start_child)
  after_each(stop_child)

  it("keeps its menu narrow, a row per item, when an item's description is long", function()
    child([[
      _G.complete_long = function(findstart)
        if findstart == 1 then
          return 0
        end
        local menu = string.rep("a long description ", 20)
        return { { word = "/clear", menu = menu }, { word = "/close", menu = menu } }
      end
      vim.bo.completefunc = "v:lua.complete_long"
    ]])
    press("i/cl<C-x><C-u>")
    local popup = eventually([[
      for _, win in ipairs(vim.api.nvim_list_wins()) do
        local lines = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
        if vim.api.nvim_win_get_config(win).relative ~= "" and table.concat(lines):find("/clear", 1, true) then
          return { width = vim.api.nvim_win_get_width(win), screen_rows = vim.api.nvim_win_text_height(win, {}).all }
        end
      end
    ]])
    assert.is_table(popup)
    assert.is_true(popup.width <= WIDTH / 2, vim.inspect(popup))
    assert.equals(2, popup.screen_rows, vim.inspect(popup))
  end)
end)

describe("LSP progress", function()
  before_each(start_child)
  after_each(stop_child)

  it("shows in the bottom-left corner", function()
    child([[
      local client_id = vim.lsp.start({
        name = "fake-lsp",
        cmd = function()
          return {
            request = function(method, _, callback)
              if method == "initialize" then
                callback(nil, { capabilities = {} })
              end
              return true, 1
            end,
            notify = function() return true end,
            is_closing = function() return false end,
            terminate = function() end,
          }
        end,
      })
      vim.wait(1000, function()
        return vim.lsp.get_client_by_id(client_id).initialized
      end)
      vim.lsp.handlers["$/progress"](nil, {
        token = "indexing",
        value = { kind = "begin", title = "Indexing workspace" },
      }, { client_id = client_id, method = "$/progress" })
    ]])
    -- Waited for in the child: noice draws from timers, which never fired while eventually() polled.
    local popup = child([[
      local found
      vim.wait(5000, function()
        for _, win in ipairs(vim.api.nvim_list_wins()) do
          local lines = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
          if vim.api.nvim_win_get_config(win).relative ~= "" and table.concat(lines):find("Indexing workspace", 1, true) then
            local pos = vim.api.nvim_win_get_position(win)
            found = { row = pos[1], col = pos[2] }
          end
        end
        return found ~= nil
      end, 20)
      return found
    ]])
    assert.is_table(popup)
    assert.equals(0, popup.col, vim.inspect(popup))
    assert.is_true(popup.row > HEIGHT * 3 / 4, vim.inspect(popup))
  end)
end)
