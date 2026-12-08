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

  it("tells the agent how to answer a top-level comment so it clears", function()
    local comment = { kind = "comment", pr = PR, id = "comment:42:T1", comment_id = 42, subject_id = "PR_7", comments = {} }
    local prompt = pr_resolver.report_prompt(PR, { { issue = comment, report = "wants a design call" } })
    assert.truthy(prompt:find("## comment:42:T1\n\nwants a design call\n\nOnce it's dealt with", 1, true))
    assert.truthy(prompt:find("`<!-- nitpick:answers 42 -->`", 1, true))
  end)
end)

describe("pr_resolver.checkout_of", function()
  local listed = table.concat({
    "worktree /repo",
    "HEAD aaa",
    "branch refs/heads/main",
    "",
    "worktree /repo/.worktrees/feature",
    "HEAD bbb",
    "branch refs/heads/feature",
    "",
    "worktree /repo/.worktrees/detached",
    "HEAD ccc",
    "detached",
    "",
  }, "\n")

  it("finds the worktree a branch is checked out in", function()
    assert.equals("/repo/.worktrees/feature", pr_resolver.checkout_of(listed, "feature"))
    assert.equals("/repo", pr_resolver.checkout_of(listed, "main"))
  end)

  it("has none for a branch not checked out, or only a prefix of one", function()
    assert.is_nil(pr_resolver.checkout_of(listed, "other"))
    assert.is_nil(pr_resolver.checkout_of(listed, "feat"))
  end)
end)

describe("pr_resolver.held", function()
  local repo

  before_each(function()
    repo = vim.fn.tempname()
    vim.fn.system({ "git", "init", "-q", "-b", "main", repo })
    vim.fn.system({ "git", "-C", repo, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "start" })
    vim.fn.system({ "git", "-C", repo, "worktree", "add", "-q", "-b", "feature", repo .. "/feature-tree" })
  end)

  after_each(function()
    vim.fn.delete(repo, "rf")
  end)

  local function pr(branch)
    return vim.tbl_extend("force", PR, { dir = repo, head_ref = branch })
  end

  it("holds a PR whose branch is checked out in an open tab", function()
    local asked
    local held = pr_resolver.held(pr("feature"), function(dir)
      asked = dir
      return 1
    end)
    assert.is_true(held)
    assert.equals(vim.uv.fs_realpath(repo .. "/feature-tree"), vim.uv.fs_realpath(asked))
  end)

  it("lets a PR go whose checkout has no tab, or that isn't checked out", function()
    local no_tab = function()
      return nil
    end
    assert.is_false(pr_resolver.held(pr("feature"), no_tab))
    assert.is_false(pr_resolver.held(pr("elsewhere"), function()
      return 1
    end))
    assert.is_false(pr_resolver.held(vim.tbl_extend("force", pr("feature"), { dir = repo .. "/missing" }), function()
      return 1
    end))
  end)
end)
