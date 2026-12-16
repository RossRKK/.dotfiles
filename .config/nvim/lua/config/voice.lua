-- Voice mode: an agent chat's prompt spoken rather than typed, and its reply heard rather than
-- read, each switched on its own. The agent-voice daemon (voice/ at the repo root) listens, finds
-- each utterance and transcribes it offline; the words are shown in the prompt as they are heard,
-- and each utterance is added to it and sent, or only what is addressed to Claude when it listens
-- for that. It also reads the prose of the agent's reply aloud. One daemon per nvim; each half is
-- on for one chat at a time, as there is one microphone and one speaker.

local M = {}

---@alias voice.State "loading"|"idle"|"listening"|"hearing"|"transcribing"|"speaking"

--- What of what is said goes to the chat: all of it, or only what follows the trigger word.
---@alias voice.Heed "everything"|"addressed"

---@class voice.Listening
---@field chat integer the session key of the chat listened to
---@field heed voice.Heed

---@class voice.Daemon
---@field send fun(command: table)

---@class voice.Options
---@field start_daemon fun(on_event: fun(event: table), on_exit: fun()): voice.Daemon? nil when it can't run here

local start_job -- defined below its caller

---@type voice.Options
local options = {
  start_daemon = function(on_event, on_exit)
    if vim.fn.executable("agent-voice") == 0 then
      return nil
    end
    return start_job(M.daemon_command(require("util.background").user_manager()), on_event, on_exit)
  end,
}

local trigger = require("util.trigger")

---@type voice.Daemon?
local daemon
---@type voice.State
local state = "loading"
---@type voice.Listening?
local listening
--- The session key of the chat whose reply is read aloud.
---@type integer?
local reading_aloud
--- The prose of that chat's reply being read aloud.
local narration = require("util.narration").new()
--- The sentences of that reply read so far, to read again when asked.
---@type string[]
local reply_read = {}
--- Spelling context for what is said in the chat listened to, as of now.
---@type fun(): string
local vocabulary = function()
  return ""
end

local receive, dictate, render, ensure_daemon, stop_listening, stop_reading, show_heard, hints, heeded, speak, wake, read_from_reply -- defined below their callers

local heard_ns = vim.api.nvim_create_namespace("voice_heard")

--- The daemon's command: given ten times a normal program's share of the CPU when a systemd user
--- manager can, so speech is made faster than it plays while builds or a browser are busy.
---@param user_manager boolean
---@return string[]
function M.daemon_command(user_manager)
  if not user_manager then
    return { "agent-voice" }
  end
  return { "systemd-run", "--user", "--scope", "--quiet", "--collect", "--property=CPUWeight=1000", "agent-voice" }
end

---@param opts voice.Options
function M.setup(opts)
  options = vim.tbl_extend("force", options, opts)
end

--- Listen to chat `key`, heeding what `heed` says, moving from any other chat or way of heeding;
--- stop if it was already listened to so.
---@param key integer
---@param heed voice.Heed
---@param chat_vocabulary fun(): string names and identifiers said in the chat, to spell them as written
function M.toggle_listening(key, heed, chat_vocabulary)
  if listening and listening.chat == key and listening.heed == heed then
    return stop_listening()
  end
  if not ensure_daemon() then
    return
  end
  local previous = listening and listening.chat
  show_heard(previous, nil)
  listening, vocabulary = { chat = key, heed = heed }, chat_vocabulary
  daemon.send({ type = "listen", vocabulary = hints() })
  if previous ~= key then
    render(previous)
  end
  render(key)
end

--- Read chat `key`'s replies aloud, moving from any other chat; stop if it was read aloud.
---@param key integer
function M.toggle_reading(key)
  if reading_aloud == key then
    return stop_reading()
  end
  if not ensure_daemon() then
    return
  end
  local previous = reading_aloud
  daemon.send({ type = "hush" })
  reading_aloud, narration, reply_read = key, require("util.narration").new(), {}
  render(previous)
  render(key)
end

--- Chat `key` has ended: what voice mode does for it stops.
---@param key integer
function M.forget(key)
  if listening and listening.chat == key then
    stop_listening()
  end
  if reading_aloud == key then
    stop_reading()
  end
end

--- A piece of chat `key`'s reply has streamed in; its sentences are read aloud as they end.
---@param key integer
---@param text string
function M.reply(key, text)
  if reading_aloud == key and daemon then
    wake()
    for _, sentence in ipairs(narration:push(text)) do
      read_from_reply(sentence)
    end
  end
end

--- Chat `key`'s reply has stopped streaming text, at its end or to think or call a tool; what is
--- left of the text is read aloud, as no space after its last stop will come to end it.
---@param key integer
function M.reply_ended(key)
  if reading_aloud == key and daemon then
    wake()
    for _, sentence in ipairs(narration:finish()) do
      read_from_reply(sentence)
    end
  end
end

--- The agent in chat `key` asks permission for `action`, which is said rather than read in full.
---@param key integer
---@param action string
function M.permission_asked(key, action)
  if reading_aloud == key and daemon then
    speak("It needs your permission: " .. action)
  end
end

--- A prompt went from chat `key`: what is still being read of the last reply is old news.
---@param key integer
function M.prompted(key)
  if reading_aloud == key and daemon then
    daemon.send({ type = "hush" })
    narration, reply_read = require("util.narration").new(), {}
    wake()
  end
end

--- Read `text` aloud now, in place of whatever is being read; in no chat's name, so it needn't be
--- reading aloud.
---@param text string
function M.say(text)
  if not ensure_daemon() then
    return
  end
  daemon.send({ type = "hush" })
  wake()
  speak(text)
end

--- Read the reply read aloud so far again from its start, as when it was cut off.
function M.say_again()
  if #reply_read == 0 then
    vim.notify("Voice mode has no reply to read again", vim.log.levels.INFO)
    return
  end
  M.say(table.concat(reply_read, " "))
end

--- Stop reading aloud what is being read, leaving reading aloud on.
function M.hush()
  if daemon then
    daemon.send({ type = "hush" })
  end
end

--- An operatorfunc (g@): read aloud the text the motion or visual selection just covered.
---@param kind "line"|"char"|"block"
function M.say_region(kind)
  local mode = ({ line = "V", char = "v", block = "\22" })[kind]
  local lines = vim.fn.getregion(vim.fn.getpos("'["), vim.fn.getpos("']"), { type = mode })
  M.say(table.concat(lines, "\n"))
end

--- What voice mode is doing for chat `key`, for its prompt's title; nil when it is off there.
---@param key integer
---@return string?
function M.label(key)
  local doing = {}
  if listening and listening.chat == key then
    -- While it speaks the microphone is still open.
    local hearing = state == "speaking" and "listening" or state
    doing[#doing + 1] = listening.heed == "addressed" and (hearing .. " for " .. trigger.word) or hearing
  end
  if reading_aloud == key then
    doing[#doing + 1] = state == "speaking" and "speaking" or "reading aloud"
  end
  return #doing > 0 and ("voice: " .. table.concat(doing, ", ")) or nil
end

--- Start the daemon unless it runs; false, having said why, when it can't.
---@return boolean
function ensure_daemon()
  daemon = daemon
    or options.start_daemon(receive, function()
      daemon, state = nil, "loading"
      stop_listening()
      stop_reading()
    end)
  if not daemon then
    vim.notify("Voice mode needs agent-voice, which this machine doesn't have", vim.log.levels.WARN)
  end
  return daemon ~= nil
end

function stop_listening()
  local was = listening and listening.chat
  show_heard(was, nil)
  listening = nil
  if daemon then
    daemon.send({ type = "stop" })
  end
  render(was)
end

function stop_reading()
  local was = reading_aloud
  reading_aloud = nil
  if daemon then
    daemon.send({ type = "hush" })
  end
  narration = require("util.narration").new()
  render(was)
end

--- Have the daemon say `text`, respelled as it should sound.
---@param text string
function speak(text)
  assert(daemon)
  daemon.send({ type = "speak", text = require("util.pronunciation").respell(text) })
end

--- Read `sentence` of the reply being read aloud, keeping it to read again.
---@param sentence string
function read_from_reply(sentence)
  reply_read[#reply_read + 1] = sentence
  speak(sentence)
end

--- A sleeping Bluetooth headset clips the start of speech, so wake it before a reply is read.
function wake()
  assert(daemon)
  daemon.send({ type = "wake" })
end

--- The spelling hints for the transcriber: the trigger word first when it is listened for.
---@return string
function hints()
  local words = vocabulary()
  if listening and listening.heed == "addressed" then
    return words == "" and trigger.word or (trigger.word .. ", " .. words)
  end
  return words
end

--- What of `text` goes to the chat listened to; nil when none of it does.
---@param text string
---@return string?
function heeded(text)
  assert(listening)
  if listening.heed == "addressed" then
    return trigger.after(text)
  end
  return text
end

---@param event table
function receive(event)
  local chat = listening and listening.chat
  if event.type == "state" then
    state = event.state
    -- Speech has begun: what the chat says now is what it will be transcribed against.
    if state == "hearing" and chat and daemon then
      daemon.send({ type = "listen", vocabulary = hints() })
      -- What is said to the chat read aloud will be answered aloud.
      if chat == reading_aloud then
        wake()
      end
    else
      show_heard(chat, nil)
    end
    render(chat)
    if reading_aloud ~= chat then
      render(reading_aloud)
    end
  elseif event.type == "partial" and chat then
    show_heard(chat, heeded(event.text))
  elseif event.type == "utterance" and chat then
    show_heard(chat, nil)
    local text = heeded(event.text)
    if text then
      dictate(chat, text)
    end
  elseif event.type == "stopped_listening" and chat then
    vim.notify("Voice mode stopped listening: " .. event.reason, vim.log.levels.WARN)
    stop_listening()
  elseif event.type == "error" then
    vim.notify("Voice mode: " .. event.message, vim.log.levels.ERROR)
  end
end

--- Add `text` to chat `key`'s prompt and send it; agentic keeps it there while the agent is busy.
---@param key integer
---@param text string
function dictate(key, text)
  local live = require("agentic.session_registry").get(key)
  if not live then
    return
  end
  local buf = live.widget.buf_nrs.input
  local typed = vim.trim(table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"))
  local prompt = typed == "" and text or (typed .. " " .. text)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(prompt, "\n", { plain = true }))
  live.widget:_submit_input()
end

--- Show `text`, the words heard so far, after what is typed in chat `key`'s prompt; nil clears them.
---@param key integer?
---@param text string?
function show_heard(key, text)
  local live = key and require("agentic.session_registry").get(key)
  if not live then
    return
  end
  local buf = live.widget.buf_nrs.input
  vim.api.nvim_buf_clear_namespace(buf, heard_ns, 0, -1)
  if text then
    local row = vim.api.nvim_buf_line_count(buf) - 1
    local col = #vim.api.nvim_buf_get_lines(buf, row, row + 1, true)[1]
    -- Inline, so it wraps with the prompt rather than running off its edge.
    vim.api.nvim_buf_set_extmark(buf, heard_ns, row, col, {
      virt_text = { { (col > 0 and " " or "") .. text, "Comment" } },
      virt_text_pos = "inline",
    })
  end
end

--- Redraw chat `key`'s prompt title, which carries voice mode's label.
---@param key integer?
function render(key)
  local live = key and require("agentic.session_registry").get(key)
  if live then
    live.widget:render_header("input")
  end
end

--- Run `command` as the daemon, its stdout's JSON lines to `on_event`, its log to nvim's log dir.
---@param command string[]
---@param on_event fun(event: table)
---@param on_exit fun()
---@return voice.Daemon?
function start_job(command, on_event, on_exit)
  local log = io.open(vim.fn.stdpath("log") .. "/agent-voice.log", "a")
  local partial = ""
  local job = vim.fn.jobstart(command, {
    on_stdout = function(_, lines)
      -- A read ends mid-line; its last piece starts the next.
      lines[1] = partial .. lines[1]
      partial = table.remove(lines)
      for _, line in ipairs(lines) do
        local ok, event = pcall(vim.json.decode, line)
        if ok and type(event) == "table" then
          on_event(event)
        end
      end
    end,
    on_stderr = function(_, lines)
      if log then
        log:write(table.concat(lines, "\n"))
        log:flush()
      end
    end,
    on_exit = function(_, code)
      if log then
        log:close()
      end
      if code ~= 0 then
        vim.notify(("agent-voice exited with %d; see %s"):format(code, vim.fn.stdpath("log") .. "/agent-voice.log"), vim.log.levels.ERROR)
      end
      on_exit()
    end,
  })
  if job <= 0 then
    return nil
  end
  return {
    send = function(message)
      vim.fn.chansend(job, vim.json.encode(message) .. "\n")
    end,
  }
end

return M
