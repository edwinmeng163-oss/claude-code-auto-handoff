#!/usr/bin/env bash
# claude-code-auto-handoff — Stop hook
#
# When a Claude Code session's context usage crosses THRESHOLD_PCT, this hook
# forces Claude to write/update a handoff doc BEFORE the turn ends, then asks
# the user to run /clear. Fires at most once per session, in every project.
#
# A hook CANNOT run /clear itself, so opening a fresh session stays one manual
# keypress. The hook reads the transcript's per-turn token usage, which is
# Claude Code's internal JSONL format and may change across releases.
#
#   Opt out for one project:   touch .claude/.no-auto-handoff
#   Opt out for a run/script:   export CLAUDE_NO_AUTO_HANDOFF=1
#   Tune behavior:              edit THRESHOLD_PCT / CONTEXT_WINDOW below
#
# License: Apache-2.0

# ---- config -----------------------------------------------------------------
THRESHOLD_PCT="${AUTO_HANDOFF_THRESHOLD_PCT:-80}"      # fire when usage >= this %
CONTEXT_WINDOW="${AUTO_HANDOFF_CONTEXT_WINDOW:-200000}" # model window in tokens
# -----------------------------------------------------------------------------

# global opt-out via env (handy for headless / scripted runs)
if [ "${CLAUDE_NO_AUTO_HANDOFF:-}" = "1" ]; then
  exit 0
fi

# jq is required
if ! command -v jq >/dev/null 2>&1; then
  exit 0
fi

input=$(cat)

dir=$(printf '%s' "$input" | jq -r '.cwd // empty')
[ -z "$dir" ] && dir="${CLAUDE_PROJECT_DIR:-$PWD}"

# per-project opt-out
if [ -f "$dir/.claude/.no-auto-handoff" ]; then
  exit 0
fi

# don't re-fire inside a hook-induced continuation
if [ "$(printf '%s' "$input" | jq -r '.stop_hook_active // false')" = "true" ]; then
  exit 0
fi

# one-shot per session — marker kept in temp so it never touches any repo
session=$(printf '%s' "$input" | jq -r '.session_id // "nosession"')
marker_dir="${TMPDIR:-/tmp}/claude-auto-handoff"
mkdir -p "$marker_dir" 2>/dev/null
marker="$marker_dir/$session"
if [ -f "$marker" ]; then
  exit 0
fi

transcript=$(printf '%s' "$input" | jq -r '.transcript_path // empty')
if [ ! -f "$transcript" ]; then
  exit 0
fi

# context occupancy = input + cache_read + cache_creation of the LAST assistant turn
used=$(tail -n 400 "$transcript" | jq -Rrs '
  [ splits("\n")
    | select(length > 0)
    | (fromjson? // empty)
    | select(.message.usage.input_tokens != null)
    | .message.usage
    | (.input_tokens + (.cache_read_input_tokens // 0) + (.cache_creation_input_tokens // 0))
  ] | last // 0')
case "$used" in
  ''|*[!0-9]*) used=0 ;;
esac

pct=$(( used * 100 / CONTEXT_WINDOW ))
if [ "$pct" -lt "$THRESHOLD_PCT" ]; then
  exit 0
fi

# fire once
touch "$marker"

reason="⚠️ Context is at ~${pct}% (>= ${THRESHOLD_PCT}%). Before ending this turn, write the handoff FIRST — and only this, do not start new work:
1) Record this session's progress / key decisions / next steps / relevant file paths & commands into the project's handoff doc:
   - If STATUS.md, NEXT-SESSION.md (or Docs/NEXT-SESSION.md), HANDOFF.md, or CLAUDE.md exists, update the most relevant one in its existing format;
   - Otherwise create HANDOFF.md at the repo root.
2) Then tell the user, in one line: 'Handoff updated — you can now run /clear to start a fresh session.'

—— 中文 ——
上下文已用约 ${pct}%（≥${THRESHOLD_PCT}%）。结束本回合前请先完成交接，且只做这件事、不要开展新工作：
1) 把本 session 的进度 / 关键决策 / 下一步 / 涉及文件路径与命令，写入项目的交接文档：若存在 STATUS.md / NEXT-SESSION.md / HANDOFF.md / CLAUDE.md 则按其格式更新最相关的文件，否则在仓库根新建 HANDOFF.md。
2) 写完后用一句话提醒用户：『交接已更新，现在可以 /clear 开新 session 继续。』"

jq -cn --arg r "$reason" '{decision: "block", reason: $r}'
exit 0
