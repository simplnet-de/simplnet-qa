# Claude Code Integration Tests

Tests for Claude Code CLI hooks system and behavior.

## Hook System Test

**File:** `test-claude-hooks.py`

Tests all available Claude Code hooks by:
1. Starting a fresh Claude session in tmux
2. Configuring all hooks to log execution
3. Triggering various events (prompts, tool calls)
4. Generating a report of which hooks fired

### Usage

```bash
python3 test-claude-hooks.py
```

### Requirements

- Claude Code CLI installed (`claude --version`)
- Python 3.7+ with `libtmux` package
- tmux installed and running
- Test workspace: `/Users/jens/simplnet-de/workspace/pat`

### Output

- **Console:** Test report showing which hooks work (✅) and which don't (❌)
- **Log file:** `/tmp/claude-hooks-test.log` (detailed hook execution log)

### What It Tests

All 9 Claude Code hooks:
- SessionStart
- SessionEnd
- UserPromptSubmit
- Stop
- SubagentStop
- PreToolUse
- PostToolUse
- PreCompact
- Notification

### Interpreting Results

**✅ Working hooks** are confirmed to execute in the tested Claude Code version.

**❌ Not fired hooks** may be:
- Broken in this Claude Code version (known regression)
- Not triggered by the test sequence (e.g., PreCompact requires manual compaction)
- Expected behavior (e.g., SessionEnd only fires on exit)

### Known Issues

- **SessionStart broken in v2.0.31-34:** See [#10814](https://github.com/anthropics/claude-code/issues/10814)
- **Stop broken in v2.0.27-34:** Use v2.0.35+ for reliable Stop hook
- **ResponseComplete doesn't exist:** Use Stop hook instead (equivalent behavior)

### Version History

- **2025-11-07:** Initial version, tested on v2.0.30 and v2.0.35
