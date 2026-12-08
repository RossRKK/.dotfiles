-- config.pr_resolver: nitpick's push-and-watch resolver as the pr-resolver command, and its hand-off prompt.

local assert = require("luassert")
local pr_resolver = require("config.pr_resolver")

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
  end)
end)
