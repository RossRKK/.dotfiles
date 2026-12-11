-- nitpick's push and watch, run by the pr-resolver command (pr-resolver/ in the dotfiles), and
-- its reports handed to a new agent chat on the PR's branch.

local M = {}

local report_prompt -- defined below its caller

--- nitpick's hold: no fix is pushed into a stack while a tab's worktree owns any branch of it, as agents move along their stacks.
---@param pr nitpick.resolver.PR
---@param open_tab? fun(dir: string): integer? default config.workspace.find
---@return boolean
function M.held(pr, open_tab)
  local owners = require("util.worktree").owners(pr.dir)
  open_tab = open_tab or require("config.workspace").find
  return vim.iter(pr.stack_branches):any(function(branch)
    return owners[branch] ~= nil and open_tab(owners[branch]) ~= nil
  end)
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
      on_open = function(path, elsewhere)
        local note = elsewhere and worktree.elsewhere_note(pr.head_ref, path, elsewhere)
        require("config.agent_chat").new(vim.api.nvim_get_current_tabpage())
        require("fishmonger").send(report_prompt(pr, reports, note))
      end,
    })
  end)
end

--- The prompt that hands the reports on, left unsent for a last word.
---@param pr nitpick.resolver.PR
---@param reports nitpick.resolver.Report[]
---@param elsewhere_note? string worktree.elsewhere_note, when the tab's worktree is on another branch
---@return string
function report_prompt(pr, reports, elsewhere_note)
  local lines = {
    ("The push-and-watch resolver couldn't fix these on %s/%s#%d (%s) by itself. Pick them up:"):format(
      pr.owner,
      pr.repo,
      pr.number,
      pr.head_ref
    ),
  }
  if elsewhere_note then
    vim.list_extend(
      lines,
      { "", elsewhere_note .. ": check " .. pr.head_ref .. " out before fixing them." }
    )
  end
  for _, report in ipairs(reports) do
    vim.list_extend(lines, { "", "## " .. report.issue.id, "", report.report })
    if report.issue.kind == "comment" then
      vim.list_extend(lines, {
        "",
        ("Once it's dealt with, answer it with a comment on the PR ending in `%s`: without that line it stays on the PR's list."):format(
          require("nitpick.watch").answering(report.issue.id)
        ),
      })
    end
  end
  return table.concat(lines, "\n")
end

M.report_prompt = report_prompt

return M
