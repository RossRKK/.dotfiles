-- Layout decisions in config/greeter.lua that would otherwise show up as a
-- crowded or crooked greeter.

local assert = require("luassert")
local greeter = require("config.greeter")
local todo = require("config.todo")
require("tests.helpers.plugins").add("nitpick.nvim", "triage.nvim")
local rq = require("nitpick.queue")

--- The text of a row of chunks.
---@param chunks greeter.Chunk[]
---@return string
local function text(chunks)
  return table.concat(vim.tbl_map(function(c)
    return c[1]
  end, chunks))
end

-- Outside a repo: no queue to show over the counts.
describe("greeter.open", function()
  local todo_file = vim.fs.normalize(vim.fn.tempname() .. "-todo.md")
  local saved_file, saved_counts, saved_key, win

  before_each(function()
    vim.cmd("silent! only!")
    require("config.windows").setup()
    saved_file, saved_counts, saved_key = todo.FILE, rq.counts, rq.key
    rq.key = function() end
    todo.FILE = todo_file
    rq.counts = function(_, list)
      return list == "outbox" and { 1, 0, 0, 0, 0 } or { 0, 2, 0, 0 }
    end
    win = vim.api.nvim_get_current_win()
  end)

  after_each(function()
    todo.FILE, rq.counts, rq.key = saved_file, saved_counts, saved_key
    vim.api.nvim_del_augroup_by_name("main_companions")
    vim.cmd("silent! only!")
  end)

  local function todo_windows()
    return vim.tbl_filter(function(w)
      return vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(w)) == todo_file
    end, vim.api.nvim_tabpage_list_wins(0))
  end

  it("holds the queue to its lines, with the todo list under it taking the rest", function()
    local area = vim.api.nvim_win_get_height(win)
    greeter.open(win)

    local buf = vim.api.nvim_win_get_buf(win)
    assert.is_true(greeter.is_greeter(buf))
    assert.equals(2, vim.api.nvim_buf_line_count(buf))
    assert.equals(2, vim.api.nvim_win_get_height(win))
    local list = assert(todo_windows()[1])
    assert.equals(
      vim.fn.win_screenpos(win)[1] + 3,
      vim.fn.win_screenpos(list)[1],
      "under the queue and its statusline"
    )
    assert.equals(area - 3, vim.api.nvim_win_get_height(list))
    assert.equals(win, vim.api.nvim_get_current_win())
  end)

  it("centres the queue's lines as one block in its window", function()
    greeter.open(win)
    local rows = { "\u{f4af} 2 need you   Space rq", "\u{f407} 1 to fix   Space rm" }
    local widest = math.max(vim.fn.strdisplaywidth(rows[1]), vim.fn.strdisplaywidth(rows[2]))
    local pad = (" "):rep(math.floor((vim.api.nvim_win_get_width(win) - widest) / 2))
    assert.same(
      { pad .. rows[1], pad .. rows[2] },
      vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
    )
  end)

  it("centres the queue again when its window is resized", function()
    greeter.setup()
    greeter.open(win)
    vim.cmd("vsplit")
    local buf = vim.api.nvim_win_get_buf(win)
    local before = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1]:match("^ *")
    vim.api.nvim_win_set_width(win, 40)
    -- Fired by hand: a headless nvim has no UI to redraw for, so never fires it itself.
    vim.api.nvim_exec_autocmds("WinResized", {})
    local after = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1]:match("^ *")
    vim.api.nvim_del_augroup_by_name("workspace_greeter")
    assert.is_true(#after < #before)
  end)

  it("does not stack a second todo list when reopened", function()
    greeter.open(win)
    greeter.open(win)
    assert.equals(1, #todo_windows())
  end)

  it("keeps the queue's window options to the greeter, not a file shown after it", function()
    vim.o.number = true
    greeter.open(win)
    assert.is_false(vim.wo[win].number)

    local file = vim.api.nvim_create_buf(true, false)
    vim.api.nvim_buf_set_name(file, vim.fn.tempname())
    vim.api.nvim_win_set_buf(win, file)
    assert.is_true(vim.wo[win].number)
    vim.o.number = false
  end)
end)

describe("greeter.queue_rows", function()
  local saved

  before_each(function()
    saved = { counts = rq.counts, fetching = rq.fetching }
    rq.fetching = function()
      return false
    end
  end)

  after_each(function()
    rq.counts, rq.fetching = saved.counts, saved.fetching
  end)

  it("lists what is waiting on me, then on my own PRs", function()
    rq.counts = function(_, list)
      return list == "outbox" and { 1, 0, 0, 0, 0 } or { 0, 2, 0, 0 }
    end
    assert.same(
      { "\u{f4af} 2 need you   Space rq", "\u{f407} 1 to fix   Space rm" },
      vim.tbl_map(text, greeter.queue_rows("/repo"))
    )
  end)

  it("says nothing is waiting when no list has anything, or there is no list", function()
    rq.counts = function() end
    assert.same({ "\u{f4af} nothing waiting on you" }, vim.tbl_map(text, greeter.queue_rows("/x")))
  end)

  it("says the queue is loading, not empty, while its first fetch is in flight", function()
    rq.counts = function() end
    rq.fetching = function()
      return true
    end
    assert.same({ "\u{f4af} fetching the inbox\u{2026}" }, vim.tbl_map(text, greeter.queue_rows("/repo")))
  end)
end)

describe("greeter.draw", function()
  it("writes each row as a line, its chunks highlighted, and leaves it read-only", function()
    local buf = vim.api.nvim_create_buf(false, true)
    greeter.draw(buf, { { { "ab", "Comment" }, { "cd" } }, { { "e", "Special" } } }, 4)

    assert.same({ "abcd", "e" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
    local marks = vim.tbl_map(function(m)
      return { m[2], m[3], m[4].end_col, m[4].hl_group }
    end, vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true }))
    assert.same({ { 0, 0, 2, "Comment" }, { 1, 0, 1, "Special" } }, marks)
    assert.is_false(vim.bo[buf].modifiable)
  end)

  it("centres the rows as one block, the widest setting every row's padding", function()
    local buf = vim.api.nvim_create_buf(false, true)
    greeter.draw(buf, { { { "ab", "Comment" }, { "cd" } }, { { "e", "Special" } } }, 11)

    assert.same({ "   abcd", "   e" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
    local marks = vim.tbl_map(function(m)
      return { m[2], m[3], m[4].end_col }
    end, vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true }))
    assert.same({ { 0, 3, 5 }, { 1, 3, 4 } }, marks)
  end)

  it("does not pad rows wider than the window", function()
    local buf = vim.api.nvim_create_buf(false, true)
    greeter.draw(buf, { { { "abcdef" } } }, 4)
    assert.same({ "abcdef" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
  end)
end)

describe("greeter.pr_header", function()
  local reports = require("util.branch_reports")
  local root = "/repo/wt"
  local size = require("triage.size").summarize({ { path = "src/a.rs", additions = 12, deletions = 3 } })

  before_each(function()
    reports[root] = { branch = "b" }
    greeter.prs[root] = { branch = "b", at = 0, pr = { url = "https://github.com/o/r/pull/2" } }
    greeter.sizes[root] = size
  end)

  after_each(function()
    reports[root], greeter.prs[root], greeter.sizes[root] = nil, nil, nil
  end)

  it("gives a checked-out PR its branch's diff size", function()
    local rows = greeter.pr_header({ ref = { owner = "o", name = "r", number = 2 } })
    assert.equals(1, #rows)
    assert.equals("Size", rows[1].label)
    assert.matches("^%+12 %-3  ", text(rows[1].chunks))
  end)

  it("adds nothing to a PR not checked out here", function()
    assert.same({}, greeter.pr_header({ ref = { owner = "o", name = "r", number = 3 } }))
  end)

  it("adds nothing for a branch that changes nothing", function()
    greeter.sizes[root] = nil
    assert.same({}, greeter.pr_header({ ref = { owner = "o", name = "r", number = 2 } }))
  end)
end)

describe("greeter.queue_line", function()
  it("is absent when nothing is waiting or there is no list yet", function()
    assert.is_nil(greeter.queue_line(nil))
    assert.is_nil(greeter.queue_line({ 0, 0, 0, 0 }))
  end)

  it("lists only the non-empty tiers, what came back to me first", function()
    assert.equals(
      "\u{f4af} 1 back to you  \u{00b7}  2 need you   Space rq",
      text(greeter.queue_line({ 1, 2, 0, 0 }))
    )
  end)

  it("leaves out PRs waiting on their authors", function()
    assert.is_nil(greeter.queue_line({ 0, 0, 0, 3 }))
  end)
end)

describe("greeter.outbox_line", function()
  it("leaves out PRs that are only waiting on reviewers", function()
    assert.is_nil(greeter.outbox_line(nil))
    assert.is_nil(greeter.outbox_line({ 0, 0, 0, 0, 5 }))
  end)

  it("lists what's on me and what's about to land", function()
    assert.equals(
      "\u{f407} 1 to fix  \u{00b7}  4 to finish  \u{00b7}  2 in merge queue   Space rm",
      text(greeter.outbox_line({ 1, 0, 4, 2, 3 }))
    )
  end)
end)

describe("greeter.pr_base", function()
  local rq = require("nitpick.queue")
  local root = "/repo/wt"
  local saved_key

  before_each(function()
    greeter.prs = {}
    rq.cache = {}
    saved_key = rq.key
    rq.key = function()
      return "/repo"
    end
  end)

  after_each(function()
    greeter.prs = {}
    rq.cache = {}
    rq.key = saved_key
  end)

  local function queued(list, pr)
    rq.cache["/repo"] = rq.cache["/repo"] or { inbox = {}, outbox = {} }
    table.insert(rq.cache["/repo"][list], { pr = pr, verdict = {} })
  end

  it("answers with the open PR's base and number", function()
    greeter.prs[root] =
      { branch = "feat/b", at = 0, pr = { number = 7, state = "OPEN", baseRefName = "feat/a" } }
    local base, label = greeter.pr_base(root, "feat/b")
    assert.equals("feat/a", base)
    assert.equals("#7", label)
  end)

  it("ignores a merged or closed PR, so triage infers instead", function()
    greeter.prs[root] =
      { branch = "feat/b", at = 0, pr = { number = 7, state = "MERGED", baseRefName = "feat/a" } }
    queued("outbox", { number = 7, head = "feat/b", base = "feat/a" })
    assert.is_nil(greeter.pr_base(root, "feat/b"))
  end)

  it("trusts the greeter's 'no PR' over the queue for the same branch", function()
    greeter.prs[root] = { branch = "feat/b", at = 0, pr = false }
    queued("inbox", { number = 7, head = "feat/b", base = "feat/a" })
    assert.is_nil(greeter.pr_base(root, "feat/b"))
  end)

  it("falls back to the queue's lists before the greeter has fetched the branch", function()
    greeter.prs[root] =
      { branch = "other", at = 0, pr = { number = 1, state = "OPEN", baseRefName = "x" } }
    queued("inbox", { number = 9, head = "theirs", base = "main" })
    queued("outbox", { number = 8, head = "feat/b", base = "feat/a" })
    local base, label = greeter.pr_base(root, "feat/b")
    assert.equals("feat/a", base)
    assert.equals("#8", label)
  end)

  it("skips fork PRs, whose branch name means nothing locally", function()
    queued("inbox", { number = 9, head = "feat/b", base = "feat/a", cross_repo = true })
    assert.is_nil(greeter.pr_base(root, "feat/b"))
  end)

  it("is nil without a branch", function()
    assert.is_nil(greeter.pr_base(root, nil))
  end)
end)

-- Regression: <leader>tX closes the tab and deletes its checkout while a report
-- is in flight; acting on it ran `gh` with the deleted checkout as its cwd.
describe("greeter.fetch", function()
  local saved, calls, dir

  before_each(function()
    saved = {
      triage = package.loaded.triage,
      fetch_pr = greeter.fetch_pr,
      watch = greeter.watch,
      cache_report = greeter.cache_report,
      size = package.loaded["triage.size"],
    }
    calls = {}
    package.loaded.triage = {
      report = function(_, cb)
        cb({ branch = "feat", git_dir = "/x/.git" })
      end,
    }
    package.loaded["triage.size"] = {
      measure = function(_, cb)
        calls[#calls + 1] = "measure"
        cb(nil)
      end,
    }
    for _, name in ipairs({ "fetch_pr", "watch", "cache_report" }) do
      greeter[name] = function()
        calls[#calls + 1] = name
      end
    end
    dir = vim.fs.normalize(vim.fn.tempname())
    vim.fn.mkdir(dir, "p")
  end)

  after_each(function()
    package.loaded.triage, package.loaded["triage.size"] = saved.triage, saved.size
    greeter.fetch_pr, greeter.watch, greeter.cache_report = saved.fetch_pr, saved.watch, saved.cache_report
    vim.cmd("silent! tabonly!")
    vim.fn.delete(dir, "rf")
  end)

  --- A tab rooted at `dir`, then back to the first tab (a current tab's
  --- deleted cwd reads as "", another tab's still reads as the path).
  local function open_tab()
    vim.cmd("tabnew")
    vim.cmd.tcd(vim.fn.fnameescape(dir))
    vim.cmd("tabfirst")
  end

  for _, case in ipairs({
    {
      "acts on a report for a live tab's checkout",
      open_tab,
      { "watch", "fetch_pr", "measure", "cache_report" },
    },
    { "drops a report whose tab has closed", function() end, {} },
    {
      "drops a report whose checkout was deleted under its tab",
      function()
        open_tab()
        vim.fn.delete(dir, "rf")
      end,
      {},
    },
  }) do
    it(case[1], function()
      case[2]()
      greeter.fetch(dir)
      assert.same(case[3], calls)
    end)
  end
end)

-- The windows under the queue for a branch with a PR. The PR buffer comes from
-- a stand-in for nitpick's: the real one renders from the GitHub API.
describe("greeter's PR windows", function()
  local reports = require("util.branch_reports")
  local todo_file = vim.fs.normalize(vim.fn.tempname() .. "-todo.md")
  local repo = vim.fs.normalize(vim.fn.tempname())
  local saved, refreshes, redraws, root, win

  local function git(...)
    local res = vim.system({ "git", "-C", repo, ... }):wait()
    assert(res.code == 0, res.stderr)
  end
  vim.fn.mkdir(repo, "p")
  git("init", "-q")
  git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "init")

  --- The branch's PR as the greeter fetched it.
  local function pr(number)
    return { number = number, state = "OPEN", url = "https://github.com/o/r/pull/" .. number }
  end

  local function report(head, files)
    return {
      branch = "b",
      head = head,
      files = files or { { path = repo .. "/x.rs", rel = "x.rs", lines = { additions = 3, deletions = 1 } } },
    }
  end

  before_each(function()
    vim.cmd("silent! tabonly!")
    vim.cmd("silent! only!")
    vim.cmd.tcd(vim.fn.fnameescape(repo))
    require("config.windows").setup()
    root = repo
    saved = {
      file = todo.FILE,
      counts = rq.counts,
      key = rq.key,
      pr_buffer = package.loaded["nitpick.pr_buffer"],
      queue_buffer = package.loaded["nitpick.queue_buffer"],
    }
    rq.cache["/repo"] = { at = 0, inbox = {}, outbox = {} }
    -- Stands in for the queue view: marks the buffer it was attached to, and draws a line.
    local attached = {}
    package.loaded["nitpick.queue_buffer"] = {
      attach = function(buf)
        attached[buf] = true
        vim.bo[buf].modifiable = true
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "# Review queue" })
        vim.bo[buf].modifiable = false
      end,
      detach = function(buf)
        attached[buf] = nil
      end,
      attached = function(buf)
        return attached[buf] == true
      end,
    }
    todo.FILE = todo_file
    rq.counts = function() end
    rq.key = function()
      return "/repo"
    end
    refreshes, redraws = {}, {}
    local stand_in = {}
    function stand_in.uri(ref)
      return ("nitpick://pr/%s/%s/%d"):format(ref.owner, ref.name, ref.number)
    end
    function stand_in.buffer(ref)
      local name = stand_in.uri(ref)
      local existing = vim.fn.bufnr(name)
      if existing ~= -1 then
        return existing, false
      end
      local buf = vim.api.nvim_create_buf(false, false)
      vim.api.nvim_buf_set_name(buf, name)
      refreshes[buf] = 0
      return buf, true
    end
    function stand_in.refresh(buf)
      refreshes[buf] = refreshes[buf] + 1
    end
    function stand_in.redraw(buf)
      redraws[buf] = (redraws[buf] or 0) + 1
    end
    package.loaded["nitpick.pr_buffer"] = stand_in
    reports[root] = report("abc")
    greeter.sizes[root] = nil
    greeter.prs[root] = { branch = "b", at = 0, pr = pr(2) }
    win = vim.api.nvim_get_current_win()
  end)

  after_each(function()
    todo.FILE, rq.counts, rq.key = saved.file, saved.counts, saved.key
    package.loaded["nitpick.pr_buffer"] = saved.pr_buffer
    package.loaded["nitpick.queue_buffer"] = saved.queue_buffer
    rq.cache["/repo"] = nil
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.startswith(vim.api.nvim_buf_get_name(buf), "nitpick://") then
        vim.api.nvim_buf_delete(buf, { force = true })
      end
    end
    reports[root], greeter.sizes[root], greeter.prs[root] = nil, nil, nil
    vim.api.nvim_del_augroup_by_name("main_companions")
    vim.cmd("silent! tabonly!")
    vim.cmd("silent! only!")
  end)

  --- This tab's windows top to bottom, each as its buffer's name or filetype.
  local function column()
    local wins = vim.api.nvim_tabpage_list_wins(0)
    table.sort(wins, function(a, b)
      return vim.fn.win_screenpos(a)[1] < vim.fn.win_screenpos(b)[1]
    end)
    return vim.tbl_map(function(w)
      local buf = vim.api.nvim_win_get_buf(w)
      local name = vim.api.nvim_buf_get_name(buf)
      return name == todo_file and "todo" or name ~= "" and name or vim.bo[buf].filetype
    end, wins),
      wins
  end

  it("stacks the PR, the queue and the todo list, top to bottom", function()
    greeter.open(win)
    local names, wins = column()
    assert.same({ "nitpick://pr/o/r/2", "greeter", "todo" }, names)
    assert.equals(0, refreshes[vim.api.nvim_win_get_buf(wins[1])], "made, so loading already")
  end)

  it("holds the queue to its rows and the todo list to a share, the PR taking the rest", function()
    greeter.open(win)
    local _, wins = column()
    assert.equals(1, vim.api.nvim_win_get_height(wins[2]))
    assert.is_true(vim.wo[wins[2]].winfixheight)
    assert.same({ false, true }, { vim.wo[wins[1]].winfixheight, vim.wo[wins[3]].winfixheight })
    assert.is_true(vim.api.nvim_win_get_height(wins[1]) > vim.api.nvim_win_get_height(wins[3]))
  end)

  it("is the repo's whole queue itself for a branch without a PR, taking the room over the todo list", function()
    greeter.prs[root].pr = false
    greeter.open(win)
    local names, wins = column()
    assert.same({ "greeter", "todo" }, names)
    assert.same({ "# Review queue" }, vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(wins[1]), 0, -1, false))
    assert.is_false(vim.wo[wins[1]].winfixheight)
    assert.is_true(vim.api.nvim_win_get_height(wins[1]) > vim.api.nvim_win_get_height(wins[2]))
  end)

  it("is the queue at full height before its first fetch lands, not the counts until then", function()
    greeter.prs[root].pr = false
    rq.cache["/repo"] = nil
    greeter.open(win)
    local names, wins = column()
    assert.same({ "greeter", "todo" }, names)
    assert.same({ "# Review queue" }, vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(wins[1]), 0, -1, false))
    assert.is_true(vim.api.nvim_win_get_height(wins[1]) > vim.api.nvim_win_get_height(wins[2]))
  end)

  it("stays the queue at full height when a fetch finds none (no GitHub remote), saying why", function()
    greeter.prs[root].pr = false
    rq.cache["/repo"] = { at = 0, err = "not a GitHub repo" }
    greeter.open(win)
    local names, wins = column()
    assert.same({ "greeter", "todo" }, names)
    assert.same({ "# Review queue" }, vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(wins[1]), 0, -1, false))
    assert.is_true(vim.api.nvim_win_get_height(wins[1]) > vim.api.nvim_win_get_height(wins[2]))
  end)

  it("puts the PR away for the queue when the branch's PR goes, and the counts back when one comes", function()
    greeter.open(win)
    greeter.prs[root].pr = false
    greeter.redraw()
    assert.same({ "greeter", "todo" }, column())
    assert.same({ "# Review queue" }, vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false))
    greeter.prs[root].pr = pr(3)
    greeter.redraw()
    assert.same({ "nitpick://pr/o/r/3", "greeter", "todo" }, column())
    assert.is_nil(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)[1]:find("Review queue"))
  end)

  it("shows the branch's new PR in the same window", function()
    greeter.open(win)
    local _, before = column()
    greeter.prs[root].pr = pr(3)
    greeter.redraw()
    local names, after = column()
    assert.equals("nitpick://pr/o/r/3", names[1])
    assert.equals(before[1], after[1])
  end)

  it("refreshes a PR rendered before when it comes back into the window", function()
    greeter.open(win)
    local _, wins = column()
    local buf = vim.api.nvim_win_get_buf(wins[1])
    greeter.prs[root].pr = pr(3)
    greeter.redraw()
    greeter.prs[root].pr = pr(2)
    greeter.redraw()
    assert.equals(1, refreshes[buf])
  end)

  it("refetches the PR when the branch's HEAD moves, and only redraws it for a new size", function()
    greeter.open(win)
    local _, wins = column()
    local buf = vim.api.nvim_win_get_buf(wins[1])
    local size = require("triage.size").summarize({ { path = "x.rs", additions = 3, deletions = 1 } })
    greeter.cache_report(root, report("abc"), nil)
    assert.same({ 0, 0 }, { refreshes[buf], redraws[buf] or 0 })
    greeter.cache_report(root, report("abc"), size)
    assert.same({ 0, 1 }, { refreshes[buf], redraws[buf] })
    greeter.cache_report(root, report("def"), size)
    assert.same({ 1, 1 }, { refreshes[buf], redraws[buf] })
  end)
end)
