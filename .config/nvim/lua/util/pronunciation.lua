-- Respellings for words the voice says badly, applied to what is read aloud: an unknown
-- word guessed letter by letter, or an acronym said as a word spelt out.

local M = {}

-- Matched whole and case as written, an "s" after them kept as a plural.
local respellings = {
  -- Nix, the editor and the desktop
  nixpkgs = "nix packages",
  NixOS = "nix O S",
  nixos = "nix O S",
  dotfiles = "dot files",
  nvim = "neovim",
  Neovim = "neo vim",
  tmux = "tee mux",
  PipeWire = "pipe wire",
  WirePlumber = "wire plumber",
  macOS = "mac O S",
  iOS = "eye O S",
  -- Languages, formats and tools
  Lua = "loo-ah",
  lua = "loo-ah",
  JSON = "jason",
  YAML = "yammel",
  TOML = "tommel",
  SQL = "S Q L",
  PostgreSQL = "post gress Q L",
  Postgres = "post gress",
  gRPC = "G R P C",
  protobuf = "proto buff",
  cpp = "C plus plus",
  pytest = "pie test",
  venv = "vee env",
  npm = "N P M",
  pnpm = "P N P M",
  GitHub = "git hub",
  nginx = "engine X",
  k8s = "kubernetes",
  kubectl = "cube control",
  ONNX = "onyx",
  CUDA = "cooda",
  ggml = "G G M L",
  WebRTC = "web R T C",
  -- Shell
  sudo = "sue doh",
  stdin = "standard in",
  stdout = "standard out",
  stderr = "standard error",
  systemd = "system D",
  systemctl = "system control",
  journalctl = "journal control",
  mkdir = "make dir",
  chmod = "C H mod",
  ls = "L S",
  rm = "R M",
  -- Programming words
  async = "ay sink",
  regex = "rej ex",
  enum = "ee num",
  UUID = "U U I D",
  OAuth = "oh auth",
  i18n = "internationalisation",
  -- Abbreviations said as letters, or as a word
  SHA = "shah",
  PR = "P R",
  CLI = "C L I",
  UI = "U I",
  GUI = "gooey",
  URL = "U R L",
  TTS = "T T S",
  VAD = "V A D",
  AEC = "A E C",
  README = "read me",
  TODO = "to do",
  WIP = "work in progress",
}

--- `text` with each word the voice says badly respelled as it should sound.
---@param text string
---@return string
function M.respell(text)
  return (
    text:gsub("%f[%w][%w]+%f[%W]", function(word)
      local plural = word:match("^(.-)s$")
      return respellings[word] or (plural and respellings[plural] and (respellings[plural] .. "s")) or word
    end)
  )
end

return M
