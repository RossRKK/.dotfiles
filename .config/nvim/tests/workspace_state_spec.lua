-- util.workspace_state: the saved workspaces a restart brings back, with their Claude sessions.

local assert = require("luassert")

local state = require("util.workspace_state")

local A = "5acea7d5-42e4-48ab-bae8-c06adaa57027"
local B = "d19ff978-d52f-4cc4-91c4-54ec57bbc5bf"

describe("workspace_state.with_sessions", function()
  it("keeps the last session seen while the project's agent reports none", function()
    assert.same({ ["/p"] = { slot = 1, session = A } }, state.with_sessions({ ["/p"] = { slot = 1 } }, { ["/p"] = A }))
  end)

  it("takes the session the agent reports (after /clear) over the last one seen", function()
    assert.same(
      { ["/p"] = { slot = 1, session = B } },
      state.with_sessions({ ["/p"] = { slot = 1, session = B } }, { ["/p"] = A })
    )
  end)
end)

describe("workspace_state.restorable", function()
  local stored = {
    ["/b"] = { slot = 2, session = B },
    ["/a"] = { slot = 3, session = A },
    ["/open"] = { slot = 1 },
    ["/deleted-worktree"] = { slot = 4, session = A },
  }
  local plan = state.restorable(stored, function(dir)
    return dir == "/open"
  end, function(dir)
    return dir ~= "/deleted-worktree"
  end)

  it("reopens the projects not open here, in workspace-number order", function()
    assert.same(
      { { dir = "/b", slot = 2, session = B }, { dir = "/a", slot = 3, session = A } },
      plan.open
    )
  end)

  it("skips a project whose directory is gone and reports it", function()
    assert.same({ "/deleted-worktree" }, plan.gone)
  end)
end)

describe("workspace_state on disk", function()
  local dir, file, projects, real_fishmonger, real_workspace_open

  --- A workspace tabpage on `path` numbered `slot`, as config.workspace makes one.
  local function workspace_tab(path, slot)
    vim.cmd("tabnew")
    vim.cmd("tcd " .. vim.fn.fnameescape(path))
    vim.api.nvim_tabpage_set_var(0, "workspace_slot", slot)
    return vim.api.nvim_get_current_tabpage()
  end

  local function stored()
    return vim.json.decode(table.concat(vim.fn.readfile(file), "\n"))
  end

  local function write(projects_by_dir)
    vim.fn.mkdir(vim.fs.dirname(file), "p")
    vim.fn.writefile({ vim.json.encode(projects_by_dir) }, file)
  end

  -- tabpage -> the session id terminal 1's agent reports.
  local sessions = {}

  before_each(function()
    dir = vim.fn.resolve(vim.fn.tempname())
    for _, p in ipairs({ "/one", "/two", "/claude/projects/-one" }) do
      vim.fn.mkdir(dir .. p, "p")
    end
    file = dir .. "/state/workspaces.json"
    projects = dir .. "/claude/projects"
    sessions = {}
    real_fishmonger = package.loaded["fishmonger"]
    package.loaded["fishmonger"] = {
      tabs = function(tab)
        local id = sessions[tab]
        return id and { { slot = 1, agent = { session = id } } } or {}
      end,
    }
    state.setup({ file = file, claude_projects = projects })
  end)

  after_each(function()
    vim.cmd("tabfirst | silent! tabonly")
    vim.wait(20)
    pcall(vim.api.nvim_del_augroup_by_name, "workspace_state")
    package.loaded["fishmonger"] = real_fishmonger
    local workspace = require("config.workspace")
    workspace.open = real_workspace_open or workspace.open
    vim.fn.delete(dir, "rf")
  end)

  it("saves each workspace's directory, number and terminal 1's session", function()
    sessions[workspace_tab(dir .. "/one", 1)] = A
    sessions[workspace_tab(dir .. "/two", 2)] = B
    state.save()
    assert.same({
      [dir .. "/one"] = { slot = 1, session = A },
      [dir .. "/two"] = { slot = 2, session = B },
    }, stored())
  end)

  it("writes no file from an nvim without workspaces", function()
    state.save()
    assert.equals(0, vim.fn.filereadable(file))
  end)

  it("leaves the last session alone from an nvim that never opens a workspace", function()
    write({ [dir .. "/one"] = { slot = 1, session = A } })
    state.save()
    assert.same({ [dir .. "/one"] = { slot = 1, session = A } }, stored())
  end)

  it("replaces the last session with the first workspace opened without resuming", function()
    write({ [dir .. "/one"] = { slot = 1, session = A } })
    sessions[workspace_tab(dir .. "/two", 1)] = B
    state.save()
    assert.same({ [dir .. "/two"] = { slot = 1, session = B } }, stored())
  end)

  it("drops a workspace closed on purpose", function()
    workspace_tab(dir .. "/one", 1)
    workspace_tab(dir .. "/two", 2)
    state.save()
    vim.cmd("tabclose")
    state.save()
    assert.same({ [dir .. "/one"] = { slot = 1 } }, stored())
  end)

  it("keeps every workspace once nvim is exiting", function()
    workspace_tab(dir .. "/one", 1)
    workspace_tab(dir .. "/two", 2)
    vim.api.nvim_exec_autocmds("VimLeavePre", { group = "workspace_state" })
    vim.cmd("tabclose")
    state.save()
    assert.same({ [dir .. "/one"] = { slot = 1 }, [dir .. "/two"] = { slot = 2 } }, stored())
  end)

  it("keeps a session whose agent died before nvim did", function()
    local tab = workspace_tab(dir .. "/one", 1)
    sessions[tab] = A
    state.save()
    sessions[tab] = nil
    state.save()
    assert.same({ [dir .. "/one"] = { slot = 1, session = A } }, stored())
  end)

  describe("restore", function()
    local opened

    before_each(function()
      local workspace = require("config.workspace")
      real_workspace_open = workspace.open
      opened = {}
      workspace.open = function(path, opts)
        opened[#opened + 1] = { dir = path, resume = opts.resume, slot = opts.slot }
        workspace_tab(path, opts.slot)
      end
      write({
        [dir .. "/one"] = { slot = 1, session = A },
        [dir .. "/two"] = { slot = 2, session = { id = B, client = "terminal" } },
        [dir .. "/three"] = { slot = 3, session = "2b5e8c1a-6f0d-4c7e-9a3b-1d4f6e8a0c2b" },
        [dir .. "/gone"] = { slot = 4, session = A },
      })
      vim.fn.mkdir(dir .. "/three", "p")
      vim.fn.writefile({}, projects .. "/-one/" .. A .. ".jsonl")
      vim.fn.writefile({}, projects .. "/-one/" .. B .. ".jsonl")
    end)

    it("resumes every session with a transcript by its id, however it was saved, and opens one without fresh", function()
      state.restore()
      assert.same({
        { dir = dir .. "/one", slot = 1, resume = A },
        { dir = dir .. "/two", slot = 2, resume = B },
        { dir = dir .. "/three", slot = 3 },
      }, opened)
    end)

    it("saves the resumed projects with their sessions, and one opened after them", function()
      vim.fn.mkdir(dir .. "/four", "p")
      state.restore()
      workspace_tab(dir .. "/four", 5)
      state.save()
      assert.same({
        [dir .. "/one"] = { slot = 1, session = A },
        [dir .. "/two"] = { slot = 2, session = B },
        [dir .. "/three"] = { slot = 3 },
        [dir .. "/four"] = { slot = 5 },
      }, stored())
    end)

    it("resumes no session for one it cannot read", function()
      write({ [dir .. "/one"] = { slot = 1, session = "not a session id" } })
      state.restore()
      assert.same({ { dir = dir .. "/one", slot = 1 } }, opened)
    end)

    it("still resumes the last session once a fresh workspace has replaced it on disk", function()
      workspace_tab(dir .. "/one", 1)
      state.save()
      state.restore()
      assert.same({ { dir = dir .. "/two", slot = 2, resume = B }, { dir = dir .. "/three", slot = 3 } }, opened)
    end)
  end)
end)
