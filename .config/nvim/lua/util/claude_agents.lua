-- Claude Code's agent definitions, <dir>/**/*.md with YAML frontmatter, read for the colour an agent type declares.

local M = {}

local frontmatter -- defined below its caller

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
  local fields = {}
  local ok, lines = pcall(vim.fn.readfile, path, "", 64)
  if not ok or lines[1] ~= "---" then
    return fields
  end
  for i = 2, #lines do
    if lines[i] == "---" then
      return fields
    end
    local key, value = lines[i]:match("^(%w+):%s*(.-)%s*$")
    if key and value ~= "" then
      fields[key] = value
    end
  end
  return {}
end

return M
