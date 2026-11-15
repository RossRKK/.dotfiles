local assert = require("luassert")

local function load_options()
  package.loaded["config.options"] = nil
  require("config.options")
end

describe("options", function()
  it("starts with the mouse on", function()
    vim.o.mouse = ""
    load_options()
    assert.equals("a", vim.o.mouse)
  end)

  it("copies through the terminal by OSC 52 with no clipboard but the terminal's", function()
    if vim.fn.has("wsl") == 1 or vim.fn.has("mac") == 1 then
      return pending("WSL and macOS always have a clipboard")
    end
    local saved = { vim.env.DISPLAY, vim.env.WAYLAND_DISPLAY, vim.g.clipboard }
    vim.env.DISPLAY, vim.env.WAYLAND_DISPLAY = nil, nil
    load_options()
    local name = vim.g.clipboard and vim.g.clipboard.name
    vim.env.DISPLAY, vim.env.WAYLAND_DISPLAY, vim.g.clipboard = saved[1], saved[2], saved[3]
    assert.equals("osc52", name)
  end)

  describe("Neovide's macOS Option key", function()
    local saved

    before_each(function()
      saved = {
        neovide = vim.g.neovide,
        has = vim.fn.has,
        clipboard = vim.g.clipboard,
        no_custom_clipboard = vim.g.neovide_no_custom_clipboard,
      }
      vim.g.neovide_input_macos_option_key_is_meta = nil
    end)

    after_each(function()
      vim.g.neovide, vim.fn.has = saved.neovide, saved.has
      vim.g.clipboard, vim.g.neovide_no_custom_clipboard = saved.clipboard, saved.no_custom_clipboard
      vim.g.neovide_input_macos_option_key_is_meta = nil
    end)

    local function on(platform)
      vim.fn.has = function(feature)
        return feature == platform and 1 or 0
      end
    end

    it("sends Meta from the left Option only, on macOS", function()
      vim.g.neovide = true
      on("mac")
      load_options()
      assert.equals("only_left", vim.g.neovide_input_macos_option_key_is_meta)
    end)

    it("is left alone off macOS", function()
      vim.g.neovide = true
      on("linux")
      load_options()
      assert.is_nil(vim.g.neovide_input_macos_option_key_is_meta)
    end)

    it("is left alone outside Neovide", function()
      vim.g.neovide = nil
      on("mac")
      load_options()
      assert.is_nil(vim.g.neovide_input_macos_option_key_is_meta)
    end)
  end)
end)
