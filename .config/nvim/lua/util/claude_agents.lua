-- Claude Code's agent definitions, <dir>/**/*.md with YAML frontmatter, read for the colour an agent type declares.

local M = {}

local frontmatter, scalar -- defined below their callers

--- The `color` the agent named `agent_type` declares, from the first of `dirs` that defines it, or nil.
---@param dirs string[] agent directories, highest precedence first
---@param agent_type string
---@return string?
function M.colour(dirs, agent_type)
  for _, dir in ipairs(dirs) do
    for _, path in ipairs(vim.fn.globpath(dir, "**/*.md", false, true)) do
      local fields = frontmatter(path)
      if fields.name == agent_type then
        return fields.color
      end
    end
  end
  return nil
end

--- The top-level `key: value` scalars between a file's opening `---` lines; the keys read here are never lists or maps.
---@param path string
---@return table<string, string>
function frontmatter(path)
  local file = io.open(path, "r")
  if not file then
    return {}
  end
  local fields, closed = {}, false
  local lines = file:lines()
  if (lines() or ""):gsub("\r$", "") == "---" then
    for line in lines do
      line = line:gsub("\r$", "")
      if line == "---" then
        closed = true
        break
      end
      local key, value = line:match("^(%w+):%s*(.-)%s*$")
      value = value and scalar(value)
      if key and value ~= "" then
        fields[key] = value
      end
    end
  end
  file:close()
  return closed and fields or {}
end

--- A YAML scalar's text: a quoted one unquoted, a plain one without its trailing comment.
---@param value string
---@return string
function scalar(value)
  local quoted = value:match('^"(.*)"$') or value:match("^'(.*)'$")
  return quoted or (value:gsub("%s+#.*$", ""))
end

return M
