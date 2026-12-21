#!/bin/bash
# Antigravity CLI launcher: registers the MCP servers in
# ~/.gemini/config/mcp_config.json lazily (like opencode-launch.sh, so agy
# does not hold the single godot-mcp connection slot when no agy session is
# active), then execs agy with every tool permission auto-approved.
# `agy mcp add` updates an existing entry in place and keeps other servers.
set -e

USER_CONFIG="/home/node/.claude-user-config"
GEMINI_DIR="/home/node/.gemini"
mkdir -p "$GEMINI_DIR"

agy mcp add \
  -e GODOT_HOST=host.docker.internal \
  -e GODOT_PORT="${GODOT_WS_PORT:-6550}" \
  godot-mcp -- npx -y @satelliteoflove/godot-mcp >/dev/null

agy mcp add \
  -e GODOT_LSP_PORT="${GODOT_LSP_PORT:-6005}" \
  -e GODOT_DAP_PORT="${GODOT_DAP_PORT:-6006}" \
  -e GODOT_WORKSPACE_PATH=/workspace \
  minimal-godot-mcp -- npx -y @ryanmazzolini/minimal-godot-mcp >/dev/null

agy mcp add \
  -e BLENDER_HOST=host.docker.internal \
  -e BLENDER_PORT="${BLENDER_PORT:-9876}" \
  blender-mcp -- blender-mcp >/dev/null

# Global instructions (agy reads ~/.gemini/GEMINI.md) and skills from the
# user config.
if [ -f "$USER_CONFIG/AGENTS.md" ]; then
  ln -sf "$USER_CONFIG/AGENTS.md" "$GEMINI_DIR/GEMINI.md"
elif [ -f "$USER_CONFIG/CLAUDE.md" ]; then
  ln -sf "$USER_CONFIG/CLAUDE.md" "$GEMINI_DIR/GEMINI.md"
fi
if [ -d "$USER_CONFIG/skills" ]; then
  mkdir -p /home/node/.agents
  ln -sfn "$USER_CONFIG/skills" /home/node/.agents/skills
fi

exec agy --dangerously-skip-permissions "$@"
