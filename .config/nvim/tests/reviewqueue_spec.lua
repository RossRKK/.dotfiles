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
end)
