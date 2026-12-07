-- Voice mode: an agent chat's prompt spoken rather than typed. The agent-voice daemon
-- (voice/ at the repo root) listens, finds each utterance and transcribes it offline;
-- the words are shown in the prompt as they are heard, and each utterance is added to it and sent;
-- the prose of the agent's reply is read aloud. One daemon per nvim, on for one chat at a
-- time, as there is one microphone.

local M = {}

---@alias voice.State "loading"|"idle"|"listening"|"hearing"|"transcribing"

---@class voice.Daemon
---@field send fun(command: table)

---@class voice.Options
---@field start_daemon fun(on_event: fun(event: table), on_exit: fun()): voice.Daemon? nil when it can't run here

local start_job -- defined below its caller

---@type voice.Options
local options = {
  start_daemon = function(on_event, on_exit)
    return start_job({ "agent-voice" }, on_event, on_exit)
  end,
}

---@type voice.Daemon?
local daemon
---@type voice.State
local state = "loading"
--- The session key of the chat voice mode is on for.
---@type integer?
local active
--- The prose of that chat's reply being read aloud.
local reading = require("util.narration").new()
--- Spelling context for what is said in that chat, as of now.
---@type fun(): string
local vocabulary = function()
  return ""
end

local receive, dictate, render, switch_off, show_heard -- defined below their callers

local heard_ns = vim.api.nvim_create_namespace("voice_heard")

---@param opts voice.Options
function M.setup(opts)
  options = vim.tbl_extend("force", options, opts)
end

--- Voice mode on for chat `key`, moving it from any other chat; off if it was on for `key`.
---@param key integer
---@param chat_vocabulary fun(): string names and identifiers said in the chat, to spell them as written
function M.toggle(key, chat_vocabulary)
  if active == key then
    return switch_off()
  end
  daemon = daemon or options.start_daemon(receive, function()
    daemon, state = nil, "loading"
    switch_off()
  end)
  if not daemon then
    return vim.notify("Voice mode needs agent-voice, which this machine doesn't have", vim.log.levels.WARN)
  end
  local previous = active
  show_heard(previous, nil)
  daemon.send({ type = "hush" })
  active, vocabulary, reading = key, chat_vocabulary, require("util.narration").new()
  daemon.send({ type = "listen", vocabulary = vocabulary() })
  render(previous)
  render(key)
end

--- Chat `key` has ended: voice mode stops if it was on for it.
---@param key integer
function M.forget(key)
  if active == key then
    switch_off()
  end
end

--- A piece of chat `key`'s reply has streamed in; its sentences are read aloud as they end.
---@param key integer
---@param text string
function M.reply(key, text)
  if active == key and daemon then
    for _, sentence in ipairs(reading:push(text)) do
      daemon.send({ type = "speak", text = sentence })
    end
  end
end

--- Chat `key`'s reply has ended; the rest of it is read aloud.
---@param key integer
function M.reply_ended(key)
  if active == key and daemon then
    for _, sentence in ipairs(reading:finish()) do
      daemon.send({ type = "speak", text = sentence })
    end
  end
end

--- The agent in chat `key` asks permission for `action`, which is said rather than read in full.
---@param key integer
---@param action string
function M.permission_asked(key, action)
  if active == key and daemon then
    daemon.send({ type = "speak", text = "It needs your permission: " .. action })
  end
end

--- A prompt went from chat `key`: what is still being read of the last reply is old news.
---@param key integer
function M.prompted(key)
  if active == key and daemon then
    daemon.send({ type = "hush" })
    reading = require("util.narration").new()
  end
end

--- What voice mode is doing for chat `key`, for its prompt's title; nil when it is off there.
---@param key integer
---@return string?
function M.label(key)
  return active == key and ("voice: " .. state) or nil
end

function switch_off()
  local was = active
  show_heard(was, nil)
  active = nil
  if daemon then
    daemon.send({ type = "stop" })
  end
  reading = require("util.narration").new()
  render(was)
end

---@param event table
function receive(event)
  if event.type == "state" then
    state = event.state
    -- Speech has begun: what the chat says now is what it will be transcribed against.
    if state == "hearing" and active and daemon then
      daemon.send({ type = "listen", vocabulary = vocabulary() })
    else
      show_heard(active, nil)
    end
    render(active)
  elseif event.type == "partial" and active then
    show_heard(active, event.text)
  elseif event.type == "utterance" and active then
    show_heard(active, nil)
    dictate(active, event.text)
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
  if vim.fn.executable(command[1]) == 0 then
    return nil
  end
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
