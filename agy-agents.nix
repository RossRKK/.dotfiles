# Antigravity plugin exposing claude-agents/ as native subagents so there is a
# single source of truth for agent prompts across Claude Code and Antigravity.
{
  runCommand,
  python3,
  agentsDir,
}:

runCommand "agy-claude-agents"
  {
    nativeBuildInputs = [ python3 ];
  }
  ''
    mkdir -p "$out/agents"
    cat > "$out/plugin.json" <<'EOF'
    {
      "name": "claude-agents",
      "displayName": "Claude Code Subagents",
      "version": "1.0.0",
      "description": "Subagent definitions converted from claude-agents/."
    }
    EOF
    python3 -I ${./agy-plugins/convert_agents.py} ${agentsDir} "$out/agents"
  ''
