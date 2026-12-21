#!/bin/sh
# Claude Code PreCompact hook.
#
# Claude Code runs this before it compacts the conversation, by hand (/compact)
# or by itself (auto). What this script prints on stdout becomes extra
# instructions for the summary, so a long orchestrator session keeps the state
# that matters: goal, open PRs, live changes, running agents, waiting questions.
#
# Per-project extras: if "$CLAUDE_PROJECT_DIR/.claude/compact-focus.md" exists,
# its text is added after the base instructions.
#
# This script always exits 0. Exit code 2 would BLOCK compaction, and a broken
# hook must never do that. POSIX sh and standard tools only: works on macOS and
# Linux.

MAX_BYTES=4096

# Claude Code sends a JSON payload on stdin (trigger, session_id, ...). The text
# below is the same for every trigger, so stdin is not read: a read would wait
# for EOF and could hang if the pipe stays open.

base='When you summarize, keep: (1) the user'"'"'s current goal and latest decisions, short quotes where possible; (2) every open PR, branch and commit SHA with its review state; (3) live systems changed, armed or deployed, each with its rollback; (4) running background agents and processes: purpose, id or pid, output file; (5) questions waiting on the user and what is blocked on them; (6) rules and limits the user set; (7) exact paths, commands and numbers already established. Drop raw tool output and narration.'

out=$base
focus="${CLAUDE_PROJECT_DIR:-$PWD}/.claude/compact-focus.md"
if [ -f "$focus" ] && [ -r "$focus" ]; then
  extra=$(head -c "$MAX_BYTES" "$focus" 2>/dev/null) || extra=
  if [ -n "$extra" ]; then
    out=$(printf '%s\n\nProject focus:\n%s' "$base" "$extra")
  fi
fi

# Cap the size. A cut in the middle of the project text is fine.
printf '%s\n' "$out" | head -c "$MAX_BYTES" 2>/dev/null
exit 0
