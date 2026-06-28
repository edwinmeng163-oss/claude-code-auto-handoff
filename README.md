# claude-code-auto-handoff

[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](./LICENSE)

A tiny [Claude Code](https://docs.claude.com/en/docs/claude-code) `Stop` hook that **automatically writes a handoff document when your session's context fills up** — so you never run out of context mid-task without a clean place to continue from.

When context usage crosses a threshold (default **80%**), the hook makes Claude pause and write/update a handoff doc (your `STATUS.md`, `NEXT-SESSION.md`, `HANDOFF.md`, `CLAUDE.md`, or a new `HANDOFF.md`), then tells you to run `/clear` and start fresh.

> **Honest scope.** A hook can detect the threshold and make Claude write the doc — both fully automatic. It **cannot** run `/clear` for you (no hook can start a new session in the interactive app). So opening the fresh session stays a single manual keypress.

---

## How it works

1. Claude Code fires the `Stop` hook every time Claude finishes a turn.
2. The hook reads the session transcript and computes context usage from the last assistant turn's token counts (`input_tokens + cache_read_input_tokens + cache_creation_input_tokens`) ÷ the model's context window.
3. If usage `>= THRESHOLD_PCT` and it hasn't already fired this session, it returns:
   ```json
   { "decision": "block", "reason": "...write the handoff, then tell the user to /clear..." }
   ```
   `decision: "block"` prevents Claude from stopping and feeds `reason` back as the next instruction — so Claude writes the handoff before the turn ends.
4. You read the handoff, run `/clear`, and continue in a clean session.

It fires **at most once per session** (a one-shot marker lives in `$TMPDIR`, never in your repos), and guards against loops via the `stop_hook_active` flag.

## Requirements

- [Claude Code](https://docs.claude.com/en/docs/claude-code)
- [`jq`](https://jqlang.github.io/jq/) on your `PATH`

## Install

```bash
git clone https://github.com/edwinmeng163-oss/claude-code-auto-handoff.git
cd claude-code-auto-handoff
./install.sh
```

This copies the hook to `~/.claude/hooks/auto-handoff.sh` and registers it under `hooks.Stop` in `~/.claude/settings.json` (idempotent — safe to re-run). It takes effect in **new** Claude Code sessions.

Prefer manual setup? Copy `hooks/auto-handoff.sh` into `~/.claude/hooks/`, `chmod +x` it, and merge `settings.snippet.json` into `~/.claude/settings.json` (using the **absolute** path to the script).

## Configuration

Edit the variables at the top of `hooks/auto-handoff.sh`, or set them as environment variables:

| Variable | Default | Meaning |
| --- | --- | --- |
| `AUTO_HANDOFF_THRESHOLD_PCT` | `80` | Fire when context usage reaches this percentage |
| `AUTO_HANDOFF_CONTEXT_WINDOW` | `200000` | Model context window in tokens. Use `1000000` for the 1M-context beta |

## Opting out

- **One project:** `touch .claude/.no-auto-handoff` in that project's root.
- **One run/script (e.g. headless `claude -p`):** `export CLAUDE_NO_AUTO_HANDOFF=1`.
- **Everywhere:** run `./uninstall.sh` (removes the hook and unregisters it).

## Customizing the handoff instruction

The text Claude acts on lives in the `reason="..."` block near the bottom of `hooks/auto-handoff.sh` (English + 中文 by default). Edit it to point at your team's handoff format, ticket system, or doc layout.

## Caveats

- **New sessions only.** Settings load at session start, so install/changes apply to sessions you open afterward.
- **Internal transcript format.** Token usage is read from Claude Code's transcript JSONL, which is internal and may change between releases. If a future version moves the fields, update the `jq` filter in the script.
- **Threshold is an estimate.** Context accounting (cache tiers, tool results) is approximate; tune `THRESHOLD_PCT` to leave yourself room before auto-compaction kicks in.

## License

[Apache-2.0](./LICENSE)
