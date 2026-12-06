# claude with the repo's mods (claude-plugins/) loaded from pluginRoot.
# Mods via CLAUDE_CODE_PLUGIN_DIRS, not home-manager's `plugins`: those become
# --plugin-dir flags before the user's args, which `claude plugin test` refuses.
{
  lib,
  symlinkJoin,
  makeWrapper,
  claude-code,
  pluginRoot,
}:

symlinkJoin {
  name = "claude-code";
  paths = [ claude-code ];
  nativeBuildInputs = [ makeWrapper ];
  postBuild = ''
    wrapProgram $out/bin/claude --suffix CLAUDE_CODE_PLUGIN_DIRS : ${
      lib.escapeShellArg (
        lib.concatMapStringsSep ":" (name: "${pluginRoot}/${name}") [
          "agent-status"
          "line-end-marks"
          "session-identity"
          "subagent-progress"
          "tour"
          "triage-state"
        ]
      )
    }
  '';
  inherit (claude-code) meta;
}
