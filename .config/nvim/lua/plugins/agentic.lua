-- agentic.nvim: Claude Code as a chat, driven over ACP by claude-agent-acp
-- (claude-agent-acp.nix). That adapter runs home-manager's wrapped claude, so the
-- chat reuses its login and mods; no token. Each chat is a fishmonger tab
-- (config/agent_chat.lua), made with fishmonger's Ctrl+B a; its own UX and keys as shipped.
return {
  {
    -- Fork carrying the fishmonger-hosting patches on its main until they go upstream.
    "RossRKK/agentic.nvim",
    branch = "main",
    dev = true,
    lazy = true,
    ---@type agentic.PartialUserConfig
    opts = {
      provider = "claude-agent-acp",
      -- Agent messages are headed with the name the session's Claude goes by, as its tab is.
      agent_name = function(session_id)
        return require("config.agent_chat").agent_name(session_id)
      end,
      -- A sub-agent's block takes the colour its definition declares, as in Claude Code's own UI.
      subagent_color = function(agent_type)
        return require("config.agent_chat").subagent_colour(agent_type)
      end,
      -- A session /new or /resume starts is a fishmonger tab too, not agentic's own window.
      host_replacement = function(target, source, replaces_source)
        return require("config.agent_chat").host_replacement(target, source, replaces_source)
      end,
      -- No emoji or icon glyphs in the chat's titles, marks and spinner; words and plain marks
      -- instead. The user and agent headings keep agentic's icons.
      message_icons = { thinking = "∴", finished = "✓", stopped = "■", error = "✗" },
      diagnostic_icons = { error = "E", warn = "W", info = "I", hint = "H" },
      spinner_chars = {
        thinking = { "·", "✢", "✳", "∗", "✻", "✽" },
        searching = { "·", "✢", "✳", "∗", "✻", "✽" },
      },
      -- A sub-agent's work shows as a running summary on its Agent call, not as calls of its own.
      tool_calls = { subagent_activity = "summary" },
      -- The prompt's / and @ menus select nothing, so Enter keeps what was typed and only Tab completes.
      completion = { preselect = false },
      -- The prompt's title is a function, so its buffer name (in the statusline) is set here.
      -- No wrap marker in the chat's prose; agentic sets these :setlocal, so a host window's other tabs keep theirs.
      windows = {
        chat = { win_opts = { showbreak = "NONE" } },
        input = { buffer_name = "Prompt", win_opts = { showbreak = "NONE" } },
        code = { win_opts = { showbreak = "NONE" } },
        files = { win_opts = { showbreak = "NONE" } },
        diagnostics = { win_opts = { showbreak = "NONE" } },
        todos = { win_opts = { showbreak = "NONE" } },
      },
      -- Unbound: in a fishmonger tab agentic's close hid the prompt and left the chat behind.
      keymaps = { widget = { close = {} } },
      -- Voice mode (config/voice.lua) reads the reply aloud, hushing when a new prompt goes.
      hooks = {
        on_session_update = function(data)
          local update = data.update
          if update.sessionUpdate == "agent_message_chunk" and update.content and update.content.type == "text" then
            require("config.voice").reply(data.session_key, update.content.text)
          else
            require("config.voice").reply_ended(data.session_key)
          end
        end,
        on_response_complete = function(data)
          require("config.voice").reply_ended(data.session_key)
        end,
        on_request_permission = function(data)
          local call = data.request.toolCall
          require("config.voice").permission_asked(data.session_key, call and call.title or "a tool")
        end,
        on_prompt_submit = function(data)
          require("config.voice").prompted(data.session_key)
        end,
      },
      -- Each panel's title is a bar across its window, not a centred island.
      header_align = "full",
      headers = {
        chat = { title = "Agentic Chat" },
        input = function(parts, session_state)
          return require("config.agent_chat").input_header(parts, session_state)
        end,
        code = { title = "Selected Code Snippets" },
        files = { title = "Referenced Files" },
        diagnostics = { title = "Diagnostics" },
        todos = { title = "Tasks list" },
      },
    },
  },
}
