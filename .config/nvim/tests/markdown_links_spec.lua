local assert = require("luassert")
local links = require("util.markdown_links")

-- A directory holding the files the links below point at.
local base = vim.fn.tempname()
vim.fn.mkdir(base .. "/notes", "p")
for _, name in ipairs({ "other.md", "code.py", "a b.txt", "notes/r.md" }) do
  vim.fn.writefile({}, base .. "/" .. name)
end

--- What `target_at` finds, from `base`, with the cursor on the first `needle` in a markdown buffer of `lines`.
---@param lines string[]
---@param needle string
---@param filetype? string
local function target_on(lines, needle, filetype)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = filetype or "markdown"
  for row, line in ipairs(lines) do
    local col = line:find(needle, 1, true)
    if col then
      local target = links.target_at(buf, { row, col - 1 }, base)
      vim.api.nvim_buf_delete(buf, { force = true })
      return target
    end
  end
  error("needle not in lines: " .. needle)
end

--- The URL `target_at` finds, nil when it finds none or a file.
local function url_on(...)
  local target = target_on(...)
  return target and target.kind == "url" and target.url or nil
end

---@param path string
---@param line? integer
local function file(path, line)
  return { kind = "file", path = vim.fs.normalize(path), line = line }
end

describe("markdown_links.target_at", function()
  it("finds an inline link's URL, from its text or its destination", function()
    local lines = { "See [the docs](https://example.com/a?b=1) here." }
    assert.equals("https://example.com/a?b=1", url_on(lines, "docs"))
    assert.equals("https://example.com/a?b=1", url_on(lines, "example"))
  end)

  it("finds any scheme, an angle-bracketed destination unwrapped", function()
    assert.equals("mailto:me@example.com", url_on({ "[mail](mailto:me@example.com)" }, "mail"))
    assert.equals("http://x.test/a b", url_on({ "[x](<http://x.test/a b>)" }, "x"))
  end)

  it("finds an autolink's URL", function()
    assert.equals("https://example.com", url_on({ "Go to <https://example.com> now." }, "example"))
  end)

  it("resolves a reference link to its definition's URL", function()
    local lines =
      { "Read [the guide][Guide] and [guide].", "", "[guide]: https://example.com/guide" }
    assert.equals("https://example.com/guide", url_on(lines, "the guide"))
    assert.equals("https://example.com/guide", url_on(lines, "[guide]."))
  end)

  it("finds a file relative to the base, of any type, through a reference too", function()
    assert.same(file(base .. "/other.md"), target_on({ "[other](other.md)" }, "other"))
    assert.same(file(base .. "/code.py"), target_on({ "[code](./code.py)" }, "code"))
    assert.same(file(base .. "/notes/r.md"), target_on({ "[ref][r]", "", "[r]: ./notes/r.md" }, "ref"))
    assert.same(file(base .. "/other.md"), target_on({ "[up](notes/../other.md)" }, "up"))
  end)

  it("finds an absolute file, and a percent-encoded or angle-bracketed name", function()
    assert.same(file(base .. "/code.py"), target_on({ "[abs](" .. base .. "/code.py)" }, "abs"))
    assert.same(file(base .. "/a b.txt"), target_on({ "[enc](a%20b.txt)" }, "enc"))
    assert.same(file(base .. "/a b.txt"), target_on({ "[ang](<a b.txt>)" }, "ang"))
  end)

  it("finds the line of a GitHub #L fragment, the start of a range", function()
    assert.same(file(base .. "/code.py", 12), target_on({ "[at](code.py#L12)" }, "at"))
    assert.same(file(base .. "/code.py", 3), target_on({ "[span](code.py#L3-L9)" }, "span"))
  end)

  it("finds none for a heading anchor, with or without a file, or a missing file", function()
    assert.is_nil(target_on({ "[sec](#second)" }, "sec"))
    assert.is_nil(target_on({ "[both](other.md#deep-part)" }, "both"))
    assert.is_nil(target_on({ "[gone](missing.md)" }, "gone"))
    assert.is_nil(target_on({ "[dir](notes)" }, "dir"))
  end)

  it("finds none off a link", function()
    assert.is_nil(target_on({ "plain https://example.com [x](https://example.com)" }, "plain"))
    assert.is_nil(target_on({ "[undefined][nowhere]" }, "undefined"))
  end)

  it("works in an agent chat, which registers the markdown parser", function()
    vim.treesitter.language.register("markdown", "AgenticChat")
    assert.equals("https://example.com", url_on({ "[x](https://example.com)" }, "x", "AgenticChat"))
  end)

  it("finds none in a buffer with no parser", function()
    assert.is_nil(target_on({ "[x](https://example.com)" }, "x", "no_such_language"))
  end)
end)
