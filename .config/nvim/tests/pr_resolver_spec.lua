-- config.pr_resolver: nitpick's push-and-watch resolver as the pr-resolver command, and its hand-off prompt.

local assert = require("luassert")
local pr_resolver = require("config.pr_resolver")
require("tests.helpers.plugins").add("nitpick.nvim") -- the hand-off prompt's marker is nitpick's

local PR = {
  owner = "me",
  repo = "thing",
  number = 7,
  head_ref = "feature",
  head_oid = "abc",
  base_ref = "main",
  stacked = false,
  dir = "/repo",
}

--- What `command` resolves `issue` to, waiting on the callback rather than a duration.
local function resolved(issue, command)
  local got
  pr_resolver.resolve(issue, function(resolution)
    got = resolution
  end, command)
  vim.wait(5000, function()
    return got ~= nil
  end)
  return got
end

describe("pr_resolver.resolve", function()
  it("hands the command the issue as JSON and nitpick what it prints", function()
    local issue = { kind = "check", pr = PR, id = "check:lint", name = "lint" }
    -- cat prints the issue back: what reached its stdin is what nitpick gets.
    local echoed = resolved(issue, { "cat" })
    assert.same(issue, echoed)
  end)

  it("passes a resolution through as printed", function()
    local printed = resolved({ kind = "conflict", pr = PR, id = "conflict" }, {
      "sh",
      "-c",
      [[cat >/dev/null; echo '{"kind": "fixed", "sha": "def"}']],
    })
    assert.same({ kind = "fixed", sha = "def" }, printed)
  end)

  it("fails the issue when the command prints no resolution, saying what it wrote", function()
    local broken = resolved({ kind = "conflict", pr = PR, id = "conflict" }, {
      "sh",
      "-c",
      "cat >/dev/null; echo boom >&2; exit 1",
    })
    assert.equals("failed", broken.kind)
    assert.matches("boom", broken.error)
  end)

  it("fails the issue when the command isn't there", function()
    local missing = resolved({ kind = "conflict", pr = PR, id = "conflict" }, { "no-such-pr-resolver" })
    assert.equals("failed", missing.kind)
  end)
end)

describe("pr_resolver.report_prompt", function()
  it("names the PR and gives each report under its issue", function()
    local prompt = pr_resolver.report_prompt(PR, {
      { issue = { kind = "check", pr = PR, id = "check:lint", name = "lint" }, report = "lint wants a decision" },
      { issue = { kind = "conflict", pr = PR, id = "conflict" }, report = "both sides rewrote retry()" },
    })
    assert.matches("me/thing#7 %(feature%)", prompt)
    assert.matches("## check:lint\n\nlint wants a decision", prompt)
    assert.matches("## conflict\n\nboth sides rewrote retry%(%)", prompt)
    assert.falsy(prompt:find("nitpick:answers", 1, true), "only a comment needs answering")
  end)

  it("tells the agent to check the branch out when its tab's worktree is on another", function()
    local check = { kind = "check", pr = PR, id = "check:lint", name = "lint" }
    local prompt = pr_resolver.report_prompt(PR, { { issue = check, report = "r" } }, "feature belongs to x")
    assert.truthy(prompt:find("\n\nfeature belongs to x: check feature out before fixing them.\n", 1, true))
    assert.falsy(pr_resolver.report_prompt(PR, { { issue = check, report = "r" } }):find("check feature out", 1, true))
  end)

  it("tells the agent how to answer a top-level comment so it clears", function()
    local comment = { kind = "comment", pr = PR, id = "comment:42:T1", pr_node_id = "PR_7", comments = {} }
    local prompt = pr_resolver.report_prompt(PR, { { issue = comment, report = "wants a design call" } })
    assert.truthy(prompt:find("## comment:42:T1\n\nwants a design call\n\nOnce it's dealt with", 1, true))
    assert.truthy(prompt:find("`<!-- nitpick:answers comment:42:T1 -->`", 1, true))
  end)
end)

describe("pr_resolver.held", function()
  local repo

  local function git(cwd, ...)
    local cmd = { "git", "-c", "user.name=t", "-c", "user.email=t@t", ... }
    local res = vim.system(cmd, { cwd = cwd, text = true }):wait()
    assert(res.code == 0, table.concat(cmd, " ") .. ": " .. (res.stderr or ""))
  end

  before_each(function()
    repo = vim.fn.tempname()
    vim.fn.mkdir(repo, "p")
    git(repo, "init", "-q", "-b", "main")
    git(repo, "commit", "-q", "--allow-empty", "-m", "start")
    git(repo, "branch", "lower")
    git(repo, "branch", "upper")
    git(repo, "branch", "elsewhere")
    git(repo, "worktree", "add", "-q", repo .. "/agent", "lower")
  end)

  after_each(function()
    vim.fn.delete(repo, "rf")
  end)

  local function pr(head, stack)
    return vim.tbl_extend("force", PR, { dir = repo, head_ref = head, stack_branches = stack })
  end

  local function agent_tab(dir)
    return vim.uv.fs_realpath(dir) == vim.uv.fs_realpath(repo .. "/agent") and 1 or nil
  end

  it("holds a PR whose branch an open tab's worktree owns", function()
    assert.is_true(pr_resolver.held(pr("lower", { "upper", "lower" }), agent_tab))
  end)

  it("holds every PR in the stack, not only the one the agent is on", function()
    assert.is_true(pr_resolver.held(pr("upper", { "upper", "lower" }), agent_tab))
  end)

  it("still holds once the agent has stepped off the stack to another branch", function()
    git(repo .. "/agent", "switch", "-q", "elsewhere")
    assert.is_true(pr_resolver.held(pr("lower", { "lower" }), agent_tab))
  end)

  it("lets a stack go whose owner has no tab, or that no worktree owns", function()
    assert.is_false(pr_resolver.held(pr("lower", { "lower" }), function()
      return nil
    end))
    assert.is_false(pr_resolver.held(pr("upper", { "upper" }), function()
      return 1
    end))
  end)
end)
