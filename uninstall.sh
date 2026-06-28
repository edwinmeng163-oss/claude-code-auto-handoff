#!/usr/bin/env bash
# Uninstaller for claude-code-auto-handoff: unregisters the Stop hook and
# removes the installed script. License: Apache-2.0.
set -euo pipefail

CONFIG_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
DEST="$CONFIG_DIR/hooks/auto-handoff.sh"
SETTINGS="$CONFIG_DIR/settings.json"

if ! command -v jq >/dev/null 2>&1; then
  echo "error: jq is required to edit settings.json safely." >&2
  exit 1
fi

if [ -f "$SETTINGS" ]; then
  tmp="$(mktemp)"
  jq --arg cmd "$DEST" '
    if .hooks.Stop then
      .hooks.Stop |= map(select( ((.hooks // []) | any(.command == $cmd)) | not ))
      | if (.hooks.Stop | length) == 0 then del(.hooks.Stop) else . end
    else . end
    | if (.hooks // {}) == {} then del(.hooks) else . end
  ' "$SETTINGS" > "$tmp" && mv "$tmp" "$SETTINGS"
  echo "unregistered hook from $SETTINGS"
fi

if [ -f "$DEST" ]; then
  rm -f "$DEST"
  echo "removed $DEST"
fi

echo "Done. Takes effect in NEW Claude Code sessions."
