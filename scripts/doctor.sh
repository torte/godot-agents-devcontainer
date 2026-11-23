#!/usr/bin/env bash
# Compares the optional switches set in .env (with their defaults) against
# what the running container actually has, one line per switch. A mismatch
# means the container was built or started with other settings: rebuild
# (build-time switches) or restart (runtime ones).
#
# Each switch is probed for the tool it installs, not read from an
# environment variable: the build-time switches never reach the container's
# environment. More specific checks: `npm run bridge:doctor` (the editor and
# Blender bridge), `npm run doctor:render` (draws a real frame).

set -uo pipefail

lower() { echo "$1" | tr '[:upper:]' '[:lower:]'; }

# Name, configured value (the defaults match devcontainer.json), and when a
# change takes effect.
SWITCHES=(
  "HEADROOM|$(lower "${HEADROOM:-off}")|build"
  "AUDIO|$(lower "${AUDIO:-off}")|build"
  "AUDIO_MUSIC|$(lower "${AUDIO_MUSIC:-off}")|build"
  "SPEECH|$(lower "${SPEECH:-off}")|build"
  "AUDIO_STEMS|$(lower "${AUDIO_STEMS:-off}")|build"
  "BARK|$(lower "${BARK:-off}")|build"
  "BLENDER|$(lower "${BLENDER:-off}")|build"
  "EXPORT_TEMPLATES|$(lower "${EXPORT_TEMPLATES:-off}")|build"
  "RENDER_OPENGL|$(lower "${RENDER_OPENGL:-off}")|build"
  "RENDER_VULKAN|$(lower "${RENDER_VULKAN:-off}")|build"
  "RENDER_DEFAULT|$(lower "${RENDER_DEFAULT:-opengl}")|runtime"
  "GODOT_VERSION|${GODOT_VERSION:-4.7.2}|build"
)

# Runs inside the container and prints NAME=value lines.
# RENDER_OPENGL is read from the image environment the build bakes in: its
# Mesa GL packages also arrive as dependencies of other switches (Blender),
# so their presence proves nothing. Vulkan's lavapipe driver only comes with
# RENDER_VULKAN.
PROBE='
has() { "$@" >/dev/null 2>&1 && echo on || echo off; }
echo "HEADROOM=$(has command -v headroom)"
echo "AUDIO=$(has python3 -c "import pedalboard")"
echo "AUDIO_MUSIC=$(has command -v fluidsynth)"
echo "SPEECH=$(has sh -c "command -v espeak-ng && test -f /opt/kokoro/kokoro-v1.0.onnx")"
echo "AUDIO_STEMS=$(has command -v demucs)"
echo "BARK=$(has python3 -c "import transformers; from transformers import BarkModel")"
echo "BLENDER=$(has command -v blender)"
echo "EXPORT_TEMPLATES=$(has sh -c "ls -d /usr/local/share/godot/export_templates/*/")"
gl=$(echo "${RENDER_OPENGL:-off}" | tr "[:upper:]" "[:lower:]")
[ "$gl" = on ] && command -v Xvfb >/dev/null 2>&1 || gl=off
echo "RENDER_OPENGL=$gl"
echo "RENDER_VULKAN=$(has sh -c "command -v Xvfb && ls /usr/share/vulkan/icd.d/lvp_icd*.json")"
echo "RENDER_DEFAULT=$(echo "${RENDER_DEFAULT:-}" | tr "[:upper:]" "[:lower:]")"
echo "GODOT_VERSION=$(godot --version 2>/dev/null | cut -d. -f1-3)"
'

err=$(mktemp)
trap 'rm -f "$err"' EXIT
if ! out=$(devcontainer exec --workspace-folder . bash -c "$PROBE" 2>"$err"); then
  echo "Could not probe the container (not running? start it with npm run up):" >&2
  grep -v setlocale "$err" | tail -3 >&2
  exit 1
fi

actual() { sed -n "s/^$1=//p" <<<"$out" | tail -1; }

fail=0
printf '%-17s %-8s %-10s\n' "Switch" ".env" "Container"
for entry in "${SWITCHES[@]}"; do
  IFS='|' read -r name want when <<<"$entry"
  have=$(actual "$name")
  if [ "$want" = "$have" ]; then
    status="ok"
  else
    fail=1
    [ "$when" = build ] && status="MISMATCH: npm run build && npm run up" \
      || status="MISMATCH: npm run up"
  fi
  printf '%-17s %-8s %-10s %s\n' "$name" "$want" "${have:-?}" "$status"
done

echo
if [ $fail -eq 0 ]; then
  echo "Doctor: OK, the container matches .env."
else
  echo "Doctor: FAIL, the container does not match .env (see MISMATCH lines)."
fi
echo "More specific checks: npm run bridge:doctor (editor bridge), npm run doctor:render (draws a frame)."
exit $fail
