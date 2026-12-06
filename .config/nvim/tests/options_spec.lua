local assert = require("luassert")

describe("options", function()
  it("starts with the mouse off", function()
    vim.o.mouse = "a"
    package.loaded["config.options"] = nil
    require("config.options")
    assert.equals("", vim.o.mouse)
  end)

  it("copies through the terminal by OSC 52 with no clipboard but the terminal's", function()
    if vim.fn.has("wsl") == 1 or vim.fn.has("mac") == 1 then
      return pending("WSL and macOS always have a clipboard")
    end
    local saved = { vim.env.DISPLAY, vim.env.WAYLAND_DISPLAY, vim.g.clipboard }
    vim.env.DISPLAY, vim.env.WAYLAND_DISPLAY = nil, nil
    package.loaded["config.options"] = nil
    require("config.options")
    local name = vim.g.clipboard and vim.g.clipboard.name
    vim.env.DISPLAY, vim.env.WAYLAND_DISPLAY, vim.g.clipboard = saved[1], saved[2], saved[3]
    assert.equals("osc52", name)
  end)
end)
