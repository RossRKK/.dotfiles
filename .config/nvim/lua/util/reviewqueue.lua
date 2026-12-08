-- Inbox (<leader>rq) and outbox (<leader>rm): pickers over nitpick's
-- queue (nitpick.queue) that jump straight into a review-mode worktree tab,
-- each row with the PR's diff size by review tier (triage.size).

local M = {}

local async = require("nitpick.async")
local review_size = require("triage.size")
local pr_colour = require("nitpick.pr_colour")
local queue = require("nitpick.queue")

local sizes -- defined below its caller

--- Start nitpick's background refresh, sizing each listed PR as it lands, and
--- have its queue buffer open a PR as the pickers do, with its size.
---@param opts? { resolver?: nitpick.resolver.Resolver, hold?: fun(pr: nitpick.resolver.PR): boolean, hand_off?: fun(pr: nitpick.resolver.PR, reports: nitpick.resolver.Report[]) }
function M.setup(opts)
  opts = opts or {}
  queue.setup({ annotate = sizes, resolver = opts.resolver, hold = opts.hold })
  require("nitpick.queue_buffer").setup({
    open = function(pr, dir, list, verdict)
      M.open(pr, dir, M.open_mode(list == "outbox", verdict))
    end,
    details = M.size_details,
    hand_off = opts.hand_off,
  })
end

--- A PR's diff line in the queue buffer: the lines it asks reviewing, "+12 -3"
--- (generated files left out); none until sized. The breakdown by tier is the
--- PR header's, where the review starts.
---@param pr nitpick.queue.PR
---@return { [1]: string, [2]: string? }[][]
function M.size_details(pr)
  if not pr.size then
    return {}
  end
  local adds, dels = review_size.counts(pr.size)
  return { { { adds, "Added" }, { " " }, { dels, "Removed" } } }
end

-- ---------------------------------------------------------------------------
-- Opening a PR for review

---@alias reviewqueue.OpenMode
---| "review" # someone else's PR: review mode, PR comments opt-in as usual
---| "answer" # my PR with threads to answer or resolve: review mode + comments
---| "browse" # my PR with nothing to answer: just the tab

--- How a picked PR opens: mine only enters review mode when there are threads
--- to answer, and then with them shown.
---@param mine boolean
---@param verdict nitpick.queue.Verdict
---@return reviewqueue.OpenMode
function M.open_mode(mine, verdict)
  if not mine then
    return "review"
  end
  return verdict.review and "answer" or "browse"
end

--- Fetch the PR head so the worktree starts at what's actually on the PR (a
--- tier-2 PR is there BECAUSE it moved), open it as a workspace tab, and turn
--- review mode on there against the PR's own base.
---
--- "answer" also shows the PR's comments inline, since replying to them is the
--- point. "browse" (my own PRs, nothing to answer) just opens the tab: no
--- review mode, and no "behind the PR head" warning -- my checkout being
--- ahead of what's pushed is normal.
---@param pr nitpick.queue.PR
---@param dir string a directory inside the repo
---@param mode reviewqueue.OpenMode
function M.open(pr, dir, mode)
  if pr.cross_repo then
    -- The head lives in a fork: origin has no branch by that name, and
    -- worktree.open would quietly branch a new one off HEAD instead.
    vim.notify(
      "#" .. pr.number .. " is from a fork; not supported yet",
      vim.log.levels.WARN,
      { title = "inbox" }
    )
    return
  end

  local function on_open(path)
    if mode == "browse" then
      return
    end
    local triage = require("triage")
    if not triage.is_enabled() then
      triage.toggle()
    end
    if mode == "answer" then
      require("nitpick").set_comments_shown(true, path)
    end
    -- No set_target here: triage asks for the PR's base itself (greeter.pr_base,
    -- answered from this queue's cache until the greeter fetches the PR), and
    -- an override would stick to the parent after it merges and GitHub
    -- retargets the PR.
    -- An existing worktree keeps its own checkout: say so if it's behind.
    vim.system({ "git", "rev-parse", "HEAD" }, { cwd = path, text = true }, function(res)
      local at = vim.trim(res.stdout or "")
      if res.code == 0 and at ~= pr.head_oid then
        vim.schedule(function()
          vim.notify(
            ("worktree is at %s, PR head is %s: pull to review the latest"):format(
              at:sub(1, 8),
              pr.head_oid:sub(1, 8)
            ),
            vim.log.levels.WARN,
            { title = "inbox" }
          )
        end)
      end
    end)
  end

  local function fetched(_, err)
    if err then
      vim.notify(
        "fetch " .. pr.head .. ": " .. err,
        vim.log.levels.ERROR,
        { title = "inbox" }
      )
      return
    end
    require("util.worktree").open(pr.head, dir, { on_open = on_open })
  end
  -- git_async: a progress float, since a fetch in a big repo takes a while.
  require("util.worktree").git_async(
    dir,
    { "fetch", "origin", pr.head },
    "fetching " .. pr.head,
    fetched
  )
end

-- ---------------------------------------------------------------------------
-- Picker

--- The preview's size line, markdown: "**+12 -3** · 10 code · 5 test · …".
---@param size triage.size.Size?
---@return string
local function size_line(size)
  if not size then
    return ""
  end
  return review_size.markdown(size)
end

---@param ms integer
---@return string
local function ago(ms)
  local min = math.floor(ms / 60000)
  return min < 1 and "just now" or ("%dm ago"):format(min)
end

---@class reviewqueue.View
---@field tiers { label: string, hl: string }[]
---@field title string
---@field empty string
---@field outbox boolean

---@type table<"inbox"|"outbox", reviewqueue.View>
local VIEWS = {
  inbox = {
    tiers = queue.INBOX_TIERS,
    title = "Inbox",
    empty = "nothing needs your review",
    outbox = false,
  },
  outbox = { tiers = queue.OUTBOX_TIERS, title = "Outbox", empty = "you have no open PRs here", outbox = true },
}

-- G as in lazygit, so it takes over snacks' normal-mode jump to the bottom.
local BROWSE_KEYS = {
  ["<c-o>"] = { "browse", mode = { "n", "i" }, desc = "Open PR in browser" },
  ["G"] = { "browse", mode = "n", desc = "Open PR in browser" },
}
-- The inbox's alone: my own PRs have no turn to hand over.
local MARK_KEYS = {
  ["<a-c>"] = { "mark_replied", mode = { "n", "i" }, desc = "Mark PR as replied to (its author's turn)" },
  ["<a-x>"] = { "mute", mode = { "n", "i" }, desc = "Mute PR until requested by name again" },
}

local show, remark -- defined below their callers

--- The picker over one of a cached entry's lists.
---@param list "inbox"|"outbox"
---@param entry nitpick.queue.Entry
---@param dir string
function show(list, entry, dir)
  local view, its = VIEWS[list], entry[list]
  local keys = view.outbox and BROWSE_KEYS or vim.tbl_extend("force", {}, BROWSE_KEYS, MARK_KEYS)
  if #its == 0 then
    vim.notify(view.empty, vim.log.levels.INFO, { title = view.title })
    return
  end
  -- The number and size columns are as wide as the widest, so the titles line up.
  local number_w, adds_w, dels_w = 0, 0, 0
  for _, it in ipairs(its) do
    number_w = math.max(number_w, #tostring(it.pr.number))
    if it.pr.size then
      local adds, dels = review_size.counts(it.pr.size)
      adds_w, dels_w = math.max(adds_w, #adds), math.max(dels_w, #dels)
    end
  end
  -- Fresh tables each time: snacks adds its own fields to an item, and the
  -- cached list outlives this picker.
  local rows = {}
  for i, it in ipairs(its) do
    local pr = it.pr
    local head = {
      ("# #%d %s"):format(pr.number, pr.title),
      "",
      ("**%s** — %s"):format(view.tiers[it.verdict.tier].label, it.verdict.reason),
    }
    for _, note in ipairs(it.verdict.notes or {}) do
      head[#head + 1] = ""
      head[#head + 1] = note
    end
    rows[i] = {
      idx = i,
      pr = pr,
      verdict = it.verdict,
      text = ("#%d %s %s %s %s"):format(pr.number, pr.title, pr.author, pr.head, it.verdict.reason),
      preview = {
        ft = "markdown",
        text = table.concat(
          vim.list_extend(head, {
            "",
            ("by @%s · `%s` → `%s`"):format(pr.author, pr.head, pr.base),
            size_line(pr.size),
            pr.url,
            "",
            ((pr.body or ""):gsub("\r", "")),
          }),
          "\n"
        ),
      },
    }
  end
  Snacks.picker.pick({
    source = "reviewqueue",
    title = ("%s · %s/%s · %s"):format(
      view.title,
      entry.repo.owner,
      entry.repo.name,
      ago(vim.uv.now() - entry.at)
    ),
    items = rows,
    preview = "preview",
    format = function(item)
      local tier = view.tiers[item.verdict.tier]
      -- Additions right-aligned, deletions left: "  +12 -3   ".
      local adds, dels = "", ""
      if item.pr.size then
        adds, dels = review_size.counts(item.pr.size)
      end
      local chunks = vim.list_extend({ { ("%-11s "):format(tier.label), tier.hl } }, pr_colour.pill(item.pr.number))
      vim.list_extend(chunks, {
        { (" "):rep(number_w - #tostring(item.pr.number) + 1) },
        { (" "):rep(adds_w - #adds) .. adds .. " ", "Added" },
        { dels .. (" "):rep(dels_w - #dels) .. "  ", "Removed" },
        { item.pr.title .. " " },
      })
      if not view.outbox then -- they're all mine: the author says nothing
        chunks[#chunks + 1] = { "@" .. item.pr.author .. " ", "SnacksPickerComment" }
      end
      chunks[#chunks + 1] = { item.verdict.reason, "SnacksPickerComment" }
      return chunks
    end,
    confirm = function(picker, item)
      picker:close()
      if item then
        M.open(item.pr, dir, M.open_mode(view.outbox, item.verdict))
      end
    end,
    actions = {
      browse = function(_, item)
        if item then
          vim.ui.open(item.pr.url)
        end
      end,
      mark_replied = function(picker, item)
        remark(picker, item, queue.mark_replied, list, entry, dir)
      end,
      mute = function(picker, item)
        remark(picker, item, queue.mute, list, entry, dir)
      end,
    },
    win = {
      input = { keys = keys },
      list = { keys = keys },
    },
  })
end

--- Apply a queue mark to the picked PR, then show the list again as it moved.
---@param picker table
---@param item table?
---@param apply fun(dir: string, pr: nitpick.queue.PR)
---@param list "inbox"|"outbox"
---@param entry nitpick.queue.Entry
---@param dir string
function remark(picker, item, apply, list, entry, dir)
  if not item then
    return
  end
  apply(dir, item.pr)
  picker:close()
  show(list, entry, dir)
end

--- <leader>rq (the inbox) / <leader>rm (the outbox) for the current repo.
--- From the cache when there is one (refreshed behind it if stale);
--- otherwise fetched now.
---@param list? "inbox"|"outbox" default "inbox"
function M.pick(list)
  list = list or "inbox"
  local title = VIEWS[list].title
  local dir = vim.fn.getcwd()
  local key = queue.key(dir)
  if not key then
    vim.notify("not in a repository", vim.log.levels.WARN, { title = title })
    return
  end
  local entry = queue.cache[key]
  if entry and entry[list] then
    show(list, entry, dir)
    if vim.uv.now() - entry.at > queue.STALE_MS then
      queue.refresh(dir)
    end
    return
  end
  local id = "reviewqueue"
  vim.notify(
    ("fetching %s…"):format(title:lower()),
    vim.log.levels.INFO,
    { id = id, title = title }
  )
  queue.refresh(dir, function(fresh)
    if fresh.err then
      vim.notify(fresh.err, vim.log.levels.ERROR, { id = id, title = title })
      return
    end
    Snacks.notifier.hide(id)
    show(list, fresh, dir)
  end)
end

-- ---------------------------------------------------------------------------
-- Diff size

--- The review-tier attributes of `paths`, as the base branch's .gitattributes say
--- (the local remote-tracking ref: attributes rarely move, so a stale fetch is
--- fine). Falls back to the checkout's own attributes when that ref isn't
--- here, and to none (path rules only, see triage.size) outside a git repo.
---@param dir string
---@param base string
---@param paths string[]
---@return table<string, triage.size.Attrs>
local function attributes(dir, base, paths)
  local stdin = review_size.attr_input(paths)
  local res = async.sh(review_size.attr_cmd("refs/remotes/origin/" .. base), dir, stdin)
  if res.code ~= 0 then
    res = async.sh(review_size.attr_cmd(), dir, stdin)
  end
  return res.code == 0 and review_size.parse_attrs(res.stdout or "") or {}
end

--- Set pr.size on each PR, one check-attr per base branch. Runs inside the
--- queue's fetch coroutine (nitpick.queue's annotate).
---@param dir string
---@param prs nitpick.queue.PR[]
function sizes(dir, prs)
  local by_base = {} ---@type table<string, nitpick.queue.PR[]>
  for _, pr in ipairs(prs) do
    by_base[pr.base] = by_base[pr.base] or {}
    table.insert(by_base[pr.base], pr)
  end
  for base, list in pairs(by_base) do
    local paths = {}
    for _, pr in ipairs(list) do
      vim.list_extend(paths, pr.files)
    end
    local attrs = attributes(dir, base, paths)
    for _, pr in ipairs(list) do
      pr.size = review_size.summarize(pr.changes, attrs)
    end
  end
end

return M
