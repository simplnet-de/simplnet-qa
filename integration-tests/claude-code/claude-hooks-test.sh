#!/bin/bash
# Universal Claude Code Hook Test Script
# Logs all hook executions to /tmp/claude-hooks-test.log

HOOK_NAME="${1:-UNKNOWN}"
LOGFILE="/tmp/claude-hooks-test.log"

# Read stdin if available (for hooks that receive JSON input)
STDIN_DATA=""
if [ ! -t 0 ]; then
    STDIN_DATA=$(cat)
fi

# Log hook execution
{
    echo "========================================="
    echo "Hook: $HOOK_NAME"
    echo "Time: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "PWD: $(pwd)"
    echo "TMUX_PANE: ${TMUX_PANE:-not set}"
    if [ -n "$STDIN_DATA" ]; then
        echo "STDIN: $STDIN_DATA"
    fi
    echo "========================================="
} >> "$LOGFILE"

# For PreToolUse hooks, return ask decision
if [ "$HOOK_NAME" = "PreToolUse" ]; then
    echo '{"decision": "ask"}'
fi

exit 0
