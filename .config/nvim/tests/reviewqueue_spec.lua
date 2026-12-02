-- The pickers over nitpick's review queue in util/reviewqueue.lua: how a picked
-- PR opens, and the picker's keys. The queue's own decisions are nitpick's
-- (its tests/queue_spec.lua).

require("tests.helpers.plugins").add("nitpick.nvim", "triage.nvim")

local assert = require("luassert")
local queue = require("nitpick.queue")
local rq = require("util.reviewqueue")

describe("reviewqueue.open_mode", function()
  it("opens mine with comments shown only when there are threads to answer", function()
    assert.equals("answer", rq.open_mode(true, { tier = 1, reason = "", review = true }))
    assert.equals("browse", rq.open_mode(true, { tier = 1, reason = "" }))
    assert.equals("review", rq.open_mode(false, { tier = 1, reason = "" }))
  end)
end)

describe("reviewqueue.pick", function()
  local saved_snacks, saved_open, saved_key, opts, opened

  before_each(function()
    saved_snacks, saved_open, saved_key = _G.Snacks, vim.ui.open, queue.key
    opts, opened = nil, nil
    _G.Snacks = { picker = {
      pick = function(o)
        opts = o
      end,
    } }
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.ui.open = function(path, _)
      opened = path
      return nil, nil
    end
    queue.key = function(_)
      return "repo"
    end
    local pr =
      { number = 7, title = "t", author = "me", head = "h", base = "main", url = "https://pr/7" }
    queue.cache.repo = {
      at = vim.uv.now(),
      repo = { owner = "o", name = "n" },
      items = { { pr = pr, verdict = { tier = 1, reason = "r" } } },
      mine = { { pr = pr, verdict = { tier = 1, reason = "r" } } },
    }
  end)

  after_each(function()
    _G.Snacks, vim.ui.open, queue.key = saved_snacks, saved_open, saved_key
    queue.cache.repo = nil
  end)

  for _, list in ipairs({ "items", "mine" }) do
    it(
      ("opens the PR in the browser on normal-mode G in either window (%s)"):format(list),
      function()
        rq.pick(list)
        for _, win in ipairs({ "input", "list" }) do
          local key = opts.win[win].keys.G
          assert.equals("n", key.mode)
          opened = nil
          opts.actions[key[1]](nil, { pr = { url = "https://pr/7" } })
          assert.equals("https://pr/7", opened)
        end
      end
    )
  end

  for _, case in ipairs({ { "<a-c>", "mark_replied" }, { "<a-x>", "mute" } }) do
    it(("hands the review queue's %s to the queue's %s, then shows the list again"):format(case[1], case[2]), function()
      local saved, marked, closed = queue[case[2]], nil, false
      queue[case[2]] = function(dir, pr)
        marked = { dir, pr.number }
      end
      rq.pick("items")
      local first = opts
      for _, win in ipairs({ "input", "list" }) do
        assert.same({ "n", "i" }, first.win[win].keys[case[1]].mode)
      end
      first.actions[first.win.input.keys[case[1]][1]]({
        close = function()
          closed = true
        end,
      }, { pr = queue.cache.repo.items[1].pr })
      queue[case[2]] = saved
      assert.same({ vim.fn.getcwd(), 7 }, marked)
      assert.is_true(closed)
      assert.are_not.equal(first, opts, "opened again on the moved list")
    end)
  end

  it("draws each row's PR number as its pill, padded to the widest number", function()
    queue.cache.repo.items[2] = { pr = vim.tbl_extend("force", queue.cache.repo.items[1].pr, { number = 12345 }), verdict = { tier = 1, reason = "r" } }
    rq.pick("items")
    local chunks = opts.format(opts.items[1])
    assert.same(require("nitpick.pr_colour").pill(7), vim.list_slice(chunks, 2, 4))
    assert.equals("     ", chunks[5][1], "under 12345's, then a gap")
  end)

  it("leaves my PRs without the review queue's marks", function()
    rq.pick("mine")
    assert.is_nil(opts.win.input.keys["<a-c>"])
    assert.is_nil(opts.win.input.keys["<a-x>"])
  end)
end)

describe("reviewqueue.setup's queue buffer", function()
  local saved, given

  before_each(function()
    saved = { setup = queue.setup, buffer_setup = require("nitpick.queue_buffer").setup, open = rq.open }
    queue.setup = function() end
    require("nitpick.queue_buffer").setup = function(opts)
      given = opts
    end
  end)

  after_each(function()
    queue.setup, rq.open = saved.setup, saved.open
    require("nitpick.queue_buffer").setup = saved.buffer_setup
  end)

  it("opens a PR as the pickers do", function()
    local opened
    rq.open = function(pr, dir, mode)
      opened = { pr.number, dir, mode }
    end
    rq.setup()
    given.open({ number = 8 }, "/repo", "mine", { tier = 1, reason = "", review = true })
    assert.same({ 8, "/repo", "answer" }, opened)
    given.open({ number = 7 }, "/repo", "items", { tier = 2, reason = "" })
    assert.same({ 7, "/repo", "review" }, opened)
  end)

  it("draws a PR's reviewed lines as a line under it, without the breakdown by tier, nothing before it is sized", function()
    rq.setup()
    local size = require("triage.size").summarize({
      { path = "a.rs", additions = 12, deletions = 3 },
      { path = "Cargo.lock", additions = 900, deletions = 0 },
    })
    assert.same({ { { "+12", "Added" }, { " " }, { "-3", "Removed" } } }, given.details({ size = size }))
    assert.same({}, given.details({}))
  end)
end)
