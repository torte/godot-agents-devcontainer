#!/bin/bash
# Codex launcher: registers the MCP servers in ~/.codex/config.toml lazily
# (like opencode-launch.sh, so Codex does not hold the single godot-mcp
# connection slot when no Codex session is active), then execs codex with
# approvals and its sandbox off: the container is the sandbox.
# `codex mcp add` updates an existing entry in place and leaves the rest of
# config.toml (model, user settings) alone.
set -e

USER_CONFIG="/home/node/.claude-user-config"
CODEX_DIR="/home/node/.codex"
mkdir -p "$CODEX_DIR"

codex mcp add godot-mcp \
  --env GODOT_HOST=host.docker.internal \
  --env GODOT_PORT="${GODOT_WS_PORT:-6550}" \
  -- npx -y @satelliteoflove/godot-mcp >/dev/null

codex mcp add minimal-godot-mcp \
  --env GODOT_LSP_PORT="${GODOT_LSP_PORT:-6005}" \
  --env GODOT_DAP_PORT="${GODOT_DAP_PORT:-6006}" \
  --env GODOT_WORKSPACE_PATH=/workspace \
  -- npx -y @ryanmazzolini/minimal-godot-mcp >/dev/null

codex mcp add blender-mcp \
  --env BLENDER_HOST=host.docker.internal \
  --env BLENDER_PORT="${BLENDER_PORT:-9876}" \
  -- blender-mcp >/dev/null

# Trust /workspace so Codex does not ask on every launch.
grep -qF '[projects."/workspace"]' "$CODEX_DIR/config.toml" 2>/dev/null ||
  printf '\n[projects."/workspace"]\ntrust_level = "trusted"\n' >>"$CODEX_DIR/config.toml"

# Global instructions and skills from the user config.
if [ -f "$USER_CONFIG/AGENTS.md" ]; then
  ln -sf "$USER_CONFIG/AGENTS.md" "$CODEX_DIR/AGENTS.md"
elif [ -f "$USER_CONFIG/CLAUDE.md" ]; then
  ln -sf "$USER_CONFIG/CLAUDE.md" "$CODEX_DIR/AGENTS.md"
fi
if [ -d "$USER_CONFIG/skills" ]; then
  mkdir -p /home/node/.agents
  ln -sfn "$USER_CONFIG/skills" /home/node/.agents/skills
fi

# The bypass flag belongs to the subcommand when there is one
# (`codex exec ...`, `codex resume ...`).
case "${1:-}" in
  exec | e | resume | fork)
    sub=$1
    shift
    exec codex "$sub" --dangerously-bypass-approvals-and-sandbox "$@" ;;
esac
exec codex --dangerously-bypass-approvals-and-sandbox "$@"
