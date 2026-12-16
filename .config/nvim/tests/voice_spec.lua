-- config.voice: voice mode drives an agent chat's prompt from agent-voice's events.
-- The daemon is faked, recording the commands sent to it; agentic's registry too.

local assert = require("luassert")

local voice, sent, events, started, exited, submitted, rendered, sessions, said

local function words()
  return said
end

local function fake_session(key)
  local input = vim.api.nvim_create_buf(false, true)
  return {
    session_key = key,
    widget = {
      buf_nrs = { input = input },
      -- As agentic's: takes the prompt and empties it, unless the agent is busy.
      _submit_input = function()
        local prompt = table.concat(vim.api.nvim_buf_get_lines(input, 0, -1, false), "\n")
        submitted[#submitted + 1] = { key = key, prompt = prompt }
        if not sessions[key].busy then
          vim.api.nvim_buf_set_lines(input, 0, -1, false, {})
        end
      end,
      render_header = function(_, name)
        rendered[#rendered + 1] = { key = key, window = name }
      end,
    },
  }
end

local function fresh(daemon_available)
  sent, started, submitted, rendered, said = {}, 0, {}, {}, "calm-otter"
  sessions = { [1] = fake_session(1), [2] = fake_session(2) }
  package.loaded["agentic.session_registry"] = {
    get = function(key)
      return sessions[key]
    end,
  }
  package.loaded["config.voice"] = nil
  voice = require("config.voice")
  voice.setup({
    start_daemon = function(on_event, on_exit)
      started = started + 1
      events, exited = on_event, on_exit
      return daemon_available ~= false and {
        send = function(command)
          sent[#sent + 1] = command
        end,
      } or nil
    end,
  })
end

local function prompt(key)
  return table.concat(vim.api.nvim_buf_get_lines(sessions[key].widget.buf_nrs.input, 0, -1, false), "\n")
end

describe("voice mode", function()
  before_each(fresh)
  after_each(function()
    package.loaded["agentic.session_registry"] = nil
  end)

  it("starts the daemon once and listens for the chat it is switched on in", function()
    voice.toggle_listening(1, "everything", words)
    events({ type = "state", state = "listening" })

    assert.equals(1, started)
    assert.same({ { type = "listen", vocabulary = "calm-otter" } }, sent)
    assert.equals("voice: listening", voice.label(1))
    assert.is_nil(voice.label(2))
  end)

  it("switched on again in the same chat, stops listening", function()
    voice.toggle_listening(1, "everything", words)
    voice.toggle_listening(1, "everything", words)

    assert.same({ type = "stop" }, sent[#sent])
    assert.is_nil(voice.label(1))
    assert.equals(1, started)
  end)

  it("moves to another chat, redrawing both prompts' titles", function()
    voice.toggle_listening(1, "everything", words)
    rendered = {}
    voice.toggle_listening(2, "everything", words)

    assert.is_nil(voice.label(1))
    assert.equals("voice: loading", voice.label(2))
    assert.same({ { key = 1, window = "input" }, { key = 2, window = "input" } }, rendered)
  end)

  it("redraws the chat's prompt title as the daemon's state changes", function()
    voice.toggle_listening(1, "everything", words)
    rendered = {}
    events({ type = "state", state = "hearing" })

    assert.equals("voice: hearing", voice.label(1))
    assert.same({ { key = 1, window = "input" } }, rendered)
  end)

  it("gives the daemon the chat's vocabulary afresh as speech begins", function()
    voice.toggle_listening(1, "everything", words)
    said = "calm-otter, config/voice.lua"
    events({ type = "state", state = "hearing" })

    assert.same({ type = "listen", vocabulary = "calm-otter, config/voice.lua" }, sent[#sent])
  end)

  it("sends each utterance as the chat's prompt", function()
    voice.toggle_listening(1, "everything", words)
    events({ type = "utterance", text = "run the tests" })

    assert.same({ { key = 1, prompt = "run the tests" } }, submitted)
    assert.equals("", prompt(1))
  end)

  it("adds an utterance after what was typed, and it stays while the agent is busy", function()
    sessions[1].busy = true
    vim.api.nvim_buf_set_lines(sessions[1].widget.buf_nrs.input, 0, -1, false, { "in config/voice.lua," })
    voice.toggle_listening(1, "everything", words)
    events({ type = "utterance", text = "rename receive" })
    events({ type = "utterance", text = "to handle" })

    assert.equals("in config/voice.lua, rename receive to handle", prompt(1))
  end)

  local function heard(key)
    local buf = sessions[key].widget.buf_nrs.input
    return vim.iter(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true }))
      :map(function(mark)
        return mark[4].virt_text[1][1]
      end)
      :totable()
  end

  it("shows the words heard so far after what is typed, and clears them as the utterance is sent", function()
    vim.api.nvim_buf_set_lines(sessions[1].widget.buf_nrs.input, 0, -1, false, { "then" })
    voice.toggle_listening(1, "everything", words)
    events({ type = "state", state = "hearing" })
    events({ type = "partial", text = "run the" })
    events({ type = "partial", text = "run the tests" })
    assert.same({ " run the tests" }, heard(1))

    events({ type = "state", state = "transcribing" })
    assert.same({}, heard(1))
  end)

  it("clears the words heard when it is switched off or moves", function()
    voice.toggle_listening(1, "everything", words)
    events({ type = "partial", text = "run" })
    voice.toggle_listening(2, "everything", words)
    assert.same({}, heard(1))

    events({ type = "partial", text = "run" })
    voice.toggle_listening(2, "everything", words)
    assert.same({}, heard(2))
  end)

  local function spoken()
    return vim.iter(sent)
      :filter(function(command)
        return command.type == "speak"
      end)
      :map(function(command)
        return command.text
      end)
      :totable()
  end

  it("reads the prose of its chat's reply aloud as each sentence ends, not another chat's", function()
    voice.toggle_reading(1)
    voice.reply(1, "Done. The tests")
    voice.reply(2, "Elsewhere. ")
    voice.reply(1, " pass\n```\nmake test\n```\n")
    voice.reply_ended(1)

    assert.same({ "Done.", "The tests pass" }, spoken())
  end)

  it("reads the last sentence of the text so far once the reply turns to a tool, and goes on afterwards", function()
    voice.toggle_reading(1)
    voice.reply(1, "Found it. Fixing now.")
    voice.reply_ended(1)
    voice.reply(1, "Fixed. ")

    assert.same({ "Found it.", "Fixing now.", "Fixed." }, spoken())
  end)

  it("says words the voice would get wrong as they should sound", function()
    voice.toggle_reading(1)
    voice.reply(1, "Bumped nixpkgs. ")

    assert.same({ "Bumped nix packages." }, spoken())
  end)

  it("says a permission request in its chat briefly", function()
    voice.toggle_reading(1)
    voice.permission_asked(1, "Bash: make test")
    voice.permission_asked(2, "Bash: rm -rf")

    assert.same({ "It needs your permission: Bash: make test" }, spoken())
  end)

  it("hushes what it is reading when a prompt is sent, and reads the next reply afresh", function()
    voice.toggle_reading(1)
    voice.reply(1, "Half a sente")
    voice.prompted(1)
    assert.same({ type = "hush" }, sent[#sent - 1])
    voice.reply(1, "New reply.")
    voice.reply_ended(1)

    assert.same({ "New reply." }, spoken())
  end)

  local function wake_count()
    return #vim.iter(sent)
      :filter(function(command)
        return command.type == "wake"
      end)
      :totable()
  end

  it("wakes the speakers as its chat is prompted, is spoken to, or its reply goes on, not another's", function()
    voice.toggle_reading(1)
    voice.toggle_listening(1, "everything", words)
    voice.prompted(1)
    assert.equals(1, wake_count())
    voice.reply_ended(1)
    voice.reply(1, "Thinking")
    assert.equals(3, wake_count())
    events({ type = "state", state = "hearing" })
    assert.equals(4, wake_count())

    voice.prompted(2)
    voice.reply(2, "Elsewhere")
    voice.toggle_listening(2, "everything", words)
    events({ type = "state", state = "hearing" })
    assert.equals(4, wake_count())
  end)

  it("listening for Claude, sends only what is said to it, shows only that as heard, and hints its name", function()
    voice.toggle_listening(1, "addressed", words)
    assert.same({ type = "listen", vocabulary = "Claude, calm-otter" }, sent[#sent])
    events({ type = "state", state = "listening" })
    assert.equals("voice: listening for Claude", voice.label(1))

    events({ type = "partial", text = "The door opens." })
    assert.same({}, heard(1))
    events({ type = "partial", text = "The door opens. Claude, add" })
    assert.same({ "add" }, heard(1))

    events({ type = "utterance", text = "The goblins charge." })
    events({ type = "utterance", text = "The door opens. Claude, add three goblins." })
    assert.same({ { key = 1, prompt = "add three goblins." } }, submitted)
  end)

  it("switches between listening to everything and for Claude in the same chat, keeping the microphone", function()
    voice.toggle_listening(1, "everything", words)
    voice.toggle_listening(1, "addressed", words)
    assert.same({ type = "listen", vocabulary = "Claude, calm-otter" }, sent[#sent])
    events({ type = "utterance", text = "no trigger" })
    assert.same({}, submitted)

    voice.toggle_listening(1, "addressed", words)
    assert.same({ type = "stop" }, sent[#sent])
    assert.is_nil(voice.label(1))
  end)

  it("reads a chat aloud apart from listening to it, each switched on its own", function()
    voice.toggle_reading(1)
    assert.equals("voice: reading aloud", voice.label(1))
    assert.equals(1, started)

    voice.toggle_listening(1, "everything", words)
    events({ type = "state", state = "speaking" })
    assert.equals("voice: listening, speaking", voice.label(1))

    voice.toggle_listening(1, "everything", words)
    assert.same({ type = "stop" }, sent[#sent])
    assert.equals("voice: speaking", voice.label(1))
    voice.reply(1, "Still heard. ")
    assert.same({ "Still heard." }, spoken())
  end)

  it("stops reading aloud when switched off again, hushing what it was saying", function()
    voice.toggle_listening(1, "everything", words)
    voice.toggle_reading(1)
    voice.toggle_reading(1)
    voice.reply(1, "Unheard. ")

    assert.same({ type = "hush" }, sent[#sent])
    assert.same({}, spoken())
    assert.equals("voice: loading", voice.label(1))
  end)

  it("reads one chat aloud at a time, redrawing both titles as it moves", function()
    voice.toggle_reading(1)
    rendered = {}
    voice.toggle_reading(2)
    voice.reply(1, "Old chat. ")
    voice.reply(2, "New chat. ")

    assert.is_nil(voice.label(1))
    assert.same({ "New chat." }, spoken())
    assert.same({ { key = 1, window = "input" }, { key = 2, window = "input" } }, rendered)
  end)

  it("reads nothing while it is off", function()
    voice.reply(1, "Done. ")
    voice.permission_asked(1, "Bash")
    assert.same({}, spoken())
  end)

  it("drops an utterance that arrives once it is off", function()
    voice.toggle_listening(1, "everything", words)
    voice.toggle_listening(1, "everything", words)
    events({ type = "utterance", text = "too late" })

    assert.same({}, submitted)
  end)

  it("stops when the chat it is on for ends, not another", function()
    voice.toggle_listening(1, "everything", words)
    voice.toggle_reading(1)
    voice.forget(2)
    assert.equals(2, #sent)

    voice.forget(1)
    assert.same({ { type = "stop" }, { type = "hush" } }, { sent[3], sent[4] })
    assert.is_nil(voice.label(1))
  end)

  it("stops listening, saying why, when the daemon loses the microphone, still reading aloud", function()
    voice.toggle_listening(1, "everything", words)
    voice.toggle_reading(1)
    local notified
    local notify = vim.notify
    vim.notify = function(msg, level, opts) ---@diagnostic disable-line: duplicate-set-field, unused-local
      notified = msg
    end
    events({ type = "stopped_listening", reason = "its recorder exited 1: gone" })
    vim.notify = notify

    assert.equals("Voice mode stopped listening: its recorder exited 1: gone", notified)
    assert.equals("voice: reading aloud", voice.label(1))
  end)

  it("is off, and starts the daemon afresh next time, when the daemon exits", function()
    voice.toggle_listening(1, "everything", words)
    voice.toggle_reading(2)
    exited()

    assert.is_nil(voice.label(1))
    assert.is_nil(voice.label(2))
    voice.toggle_listening(1, "everything", words)
    assert.equals(2, started)
  end)

  it("says so when the machine has no daemon", function()
    fresh(false)
    local notified
    local notify = vim.notify
    vim.notify = function(msg, level, opts) ---@diagnostic disable-line: duplicate-set-field, unused-local
      notified = msg
    end
    voice.toggle_listening(1, "everything", words)
    vim.notify = notify

    assert.matches("agent%-voice", notified)
    assert.is_nil(voice.label(1))
  end)
end)

describe("voice.daemon_command", function()
  local voice = require("config.voice")

  it("runs agent-voice as is without a systemd user manager", function()
    assert.same({ "agent-voice" }, voice.daemon_command(false))
  end)

  it("runs agent-voice last in a scope with ten times the default CPU weight", function()
    local cmd = voice.daemon_command(true)
    assert.equals("systemd-run", cmd[1])
    assert.is_true(vim.tbl_contains(cmd, "--scope"))
    assert.is_true(vim.tbl_contains(cmd, "--property=CPUWeight=1000"))
    assert.equals("agent-voice", cmd[#cmd])
  end)
end)

describe("reading text aloud on demand", function()
  before_each(fresh)

  local function spoken()
    return vim.iter(sent)
      :filter(function(command)
        return command.type == "speak"
      end)
      :map(function(command)
        return command.text
      end)
      :totable()
  end

  it("hushes what is being read and reads the text, respelled, starting the daemon if need be", function()
    voice.say("Bumped nixpkgs.")

    assert.equals(1, started)
    assert.same({ "hush", "wake", "speak" }, vim.tbl_map(function(command)
      return command.type
    end, sent))
    assert.same({ "Bumped nix packages." }, spoken())
  end)

  it("reads the lines or characters a motion covered", function()
    vim.cmd("enew")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "First line.", "Second line here." })
    vim.api.nvim_buf_set_mark(0, "[", 1, 0, {})
    vim.api.nvim_buf_set_mark(0, "]", 2, 0, {})
    voice.say_region("line")
    vim.api.nvim_buf_set_mark(0, "[", 2, 7, {})
    vim.api.nvim_buf_set_mark(0, "]", 2, 10, {})
    voice.say_region("char")

    assert.same({ "First line.\nSecond line here.", "line" }, spoken())
  end)

  it("reads the reply read aloud so far again from its start, until the next prompt", function()
    voice.toggle_reading(1)
    voice.reply(1, "Found it. Fixing ")
    voice.say_again()
    assert.same({ "Found it.", "Found it." }, spoken())

    voice.prompted(1)
    local notified
    local notify = vim.notify
    vim.notify = function(message) ---@diagnostic disable-line: duplicate-set-field
      notified = message
    end
    voice.say_again()
    vim.notify = notify
    assert.matches("no reply", notified)
  end)

  it("hushes what is being read, leaving reading aloud on", function()
    voice.toggle_reading(1)
    voice.hush()
    assert.same({ type = "hush" }, sent[#sent])
    assert.matches("reading aloud", voice.label(1))
  end)
end)
