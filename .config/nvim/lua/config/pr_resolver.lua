-- nitpick's push and watch, run by the pr-resolver command (pr-resolver/ in the dotfiles), and
-- its reports handed to a new agent chat on the PR's branch.

local M = {}

local report_prompt -- defined below its caller

--- nitpick's hold: a PR whose branch is checked out in an open workspace tab is being worked on, so
--- no fix is pushed under it.
---@param pr nitpick.resolver.PR
---@param open_tab? fun(dir: string): integer? default config.workspace.find
---@return boolean
function M.held(pr, open_tab)
  local listed = vim.system({ "git", "-C", pr.dir, "worktree", "list", "--porcelain" }, { text = true }):wait()
  local path = listed.code == 0 and M.checkout_of(listed.stdout, pr.head_ref) or nil
  return path ~= nil and (open_tab or require("config.workspace").find)(path) ~= nil
end

--- Where `branch` is checked out, from `git worktree list --porcelain`.
---@param porcelain string
---@param branch string
---@return string?
function M.checkout_of(porcelain, branch)
  local path
  for line in vim.gsplit(porcelain, "\n", { plain = true }) do
    path = line:match("^worktree (.+)$") or path
    if line == "branch refs/heads/" .. branch then
      return path
    end
  end
  return nil
end

--- nitpick's resolver: `issue` to pr-resolver as JSON, its resolution back to `done`.
---@param issue nitpick.resolver.Issue
---@param done fun(resolution: nitpick.resolver.Resolution)
---@param command? string[] default { "pr-resolver" }
function M.resolve(issue, done, command)
  local ok, err = pcall(
    vim.system,
    command or { "pr-resolver" },
    { stdin = vim.json.encode(issue), text = true },
    function(out)
      vim.schedule(function()
        done(M.resolution(out.stdout, out.stderr))
      end)
    end
  )
  if not ok then
    done({ kind = "failed", error = tostring(err) })
  end
end

--- What pr-resolver printed, as nitpick takes it: anything unreadable is the resolver failing.
---@param stdout string?
---@param stderr string?
---@return nitpick.resolver.Resolution
function M.resolution(stdout, stderr)
  local ok, decoded = pcall(vim.json.decode, stdout or "")
  if ok and type(decoded) == "table" and type(decoded.kind) == "string" then
    return decoded
  end
  return { kind = "failed", error = "pr-resolver printed no resolution: " .. vim.trim(stderr or stdout or "") }
end

--- nitpick's hand_off: the PR's branch as a workspace tab, a new agent chat in it, its prompt holding the reports.
---@param pr nitpick.resolver.PR
---@param reports nitpick.resolver.Report[]
function M.hand_off(pr, reports)
  local worktree = require("util.worktree")
  worktree.git_async(pr.dir, { "fetch", "origin", pr.head_ref }, "fetching " .. pr.head_ref, function(_, err)
    if err then
      vim.notify("fetch " .. pr.head_ref .. ": " .. err, vim.log.levels.ERROR, { title = "outbox" })
      return
    end
    worktree.open(pr.head_ref, pr.dir, {
      on_open = function()
        require("config.agent_chat").new(vim.api.nvim_get_current_tabpage())
        require("fishmonger").send(report_prompt(pr, reports))
      end,
    })
  end)
end

--- The prompt that hands the reports on, left unsent for a last word.
---@param pr nitpick.resolver.PR
---@param reports nitpick.resolver.Report[]
---@return string
function report_prompt(pr, reports)
  local lines = {
    ("The push-and-watch resolver couldn't fix these on %s/%s#%d (%s) by itself. Pick them up:"):format(
      pr.owner,
      pr.repo,
      pr.number,
      pr.head_ref
    ),
  }
  for _, report in ipairs(reports) do
    vim.list_extend(lines, { "", "## " .. report.issue.id, "", report.report })
    if report.issue.kind == "comment" then
      vim.list_extend(lines, {
        "",
        ("Once it's dealt with, answer it with a comment on the PR ending in `%s`: without that line it stays on the PR's list."):format(
          require("nitpick.watch").answering(report.issue.comment_id)
        ),
      })
    end
  end
  return table.concat(lines, "\n")
end

M.report_prompt = report_prompt

return M
