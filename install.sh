#!/usr/bin/env bash
# Installer for claude-code-auto-handoff.
# Copies the Stop hook into your Claude Code config and registers it,
# idempotently (safe to run more than once). License: Apache-2.0.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
SRC="$SCRIPT_DIR/hooks/auto-handoff.sh"

CONFIG_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
HOOK_DIR="$CONFIG_DIR/hooks"
DEST="$HOOK_DIR/auto-handoff.sh"
SETTINGS="$CONFIG_DIR/settings.json"

if ! command -v jq >/dev/null 2>&1; then
  echo "error: jq is required (https://jqlang.github.io/jq/). Install it, then re-run." >&2
  exit 1
fi
if [ ! -f "$SRC" ]; then
  echo "error: cannot find $SRC" >&2
  exit 1
fi

mkdir -p "$HOOK_DIR"
cp "$SRC" "$DEST"
chmod +x "$DEST"
echo "installed hook  -> $DEST"

[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"

tmp="$(mktemp)"
jq --arg cmd "$DEST" '
  .hooks //= {}
  | .hooks.Stop //= []
  | if any(.hooks.Stop[]?; ((.hooks // [])[]?.command) == $cmd)
    then .
    else .hooks.Stop += [ { "hooks": [ { "type": "command", "command": $cmd } ] } ]
    end
' "$SETTINGS" > "$tmp" && mv "$tmp" "$SETTINGS"
echo "registered hook -> $SETTINGS (hooks.Stop)"

echo
echo "Done. Takes effect in NEW Claude Code sessions."
echo "  threshold: ${AUTO_HANDOFF_THRESHOLD_PCT:-80}%   window: ${AUTO_HANDOFF_CONTEXT_WINDOW:-200000} tokens"
echo "  opt out per project:  touch .claude/.no-auto-handoff"
echo "  uninstall:            ./uninstall.sh"
