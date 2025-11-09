#!/usr/bin/env python3
"""
Claude Code Hooks Test Suite
Tests all available hooks by starting a Claude session in tmux and triggering various events.
"""

import libtmux
import time
import subprocess
import os
from pathlib import Path
from datetime import datetime

# Configuration
SESSION_NAME = "claude-hooks-test"
TEST_WORKSPACE = Path("/Users/jens/simplnet-de/workspace/pat")
HOOK_LOG = Path("/tmp/claude-hooks-test.log")
HOOK_SCRIPT = Path("/tmp/claude-hooks-test.sh")

# All hooks available in Claude Code
ALL_HOOKS = [
    "SessionStart",
    "SessionEnd",
    "UserPromptSubmit",
    "Stop",
    "SubagentStop",
    "PreToolUse",
    "PostToolUse",
    "PreCompact",
    "Notification"
]


def create_settings_with_all_hooks():
    """Create settings.local.json with all hooks configured."""
    settings = {
        "permissions": {
            "allow": [
                "Bash(ls:*)",
                "Bash(echo:*)",
                "Bash(date:*)"
            ],
            "deny": [],
            "ask": []
        },
        "hooks": {}
    }

    # Add all hooks
    for hook_name in ALL_HOOKS:
        if hook_name in ["PreToolUse", "PostToolUse"]:
            # These need matchers
            settings["hooks"][hook_name] = [{
                "matcher": "Bash*",
                "hooks": [{
                    "type": "command",
                    "command": f"{HOOK_SCRIPT} {hook_name}"
                }]
            }]
        else:
            # Others don't use matchers
            settings["hooks"][hook_name] = [{
                "hooks": [{
                    "type": "command",
                    "command": f"{HOOK_SCRIPT} {hook_name}"
                }]
            }]

    # Write settings file
    settings_file = TEST_WORKSPACE / ".claude" / "settings.local.json"
    settings_file.parent.mkdir(parents=True, exist_ok=True)

    import json
    with open(settings_file, 'w') as f:
        json.dump(settings, f, indent=2)

    print(f"✅ Created settings with {len(ALL_HOOKS)} hooks at {settings_file}")


def start_test_session():
    """Start a new Claude session in tmux."""
    server = libtmux.Server()

    # Kill existing session if any
    try:
        existing = server.sessions.get(session_name=SESSION_NAME)
        if existing:
            existing.kill()
            print(f"🗑️  Killed existing session: {SESSION_NAME}")
            time.sleep(1)
    except Exception:
        pass

    # Create new session
    session = server.new_session(
        session_name=SESSION_NAME,
        start_directory=str(TEST_WORKSPACE),
        attach=False
    )

    window = session.windows[0]
    pane = window.panes[0]

    # Set persona
    pane.cmd('set-option', '-p', '@persona', 'test')
    time.sleep(0.5)

    # Start Claude with bypassPermissions mode
    print(f"🚀 Starting Claude in session {SESSION_NAME} (with --permission-mode bypassPermissions)...")
    pane.send_keys('claude --permission-mode bypassPermissions', enter=True)
    time.sleep(5)

    return server, session, pane


def read_hook_log():
    """Read and parse the hook log."""
    if not HOOK_LOG.exists():
        return []

    hooks_fired = []
    current_hook = None

    with open(HOOK_LOG, 'r') as f:
        for line in f:
            line = line.strip()
            if line.startswith("Hook:"):
                current_hook = line.split("Hook:")[1].strip()
            elif line.startswith("Time:") and current_hook:
                timestamp = line.split("Time:")[1].strip()
                hooks_fired.append({
                    "hook": current_hook,
                    "time": timestamp
                })
                current_hook = None

    return hooks_fired


def run_test_sequence(pane):
    """Run a sequence of actions to trigger various hooks."""
    print("\n📋 Running test sequence...")

    # Test 1: Simple prompt (triggers UserPromptSubmit, Stop)
    print("  1️⃣  Sending simple prompt...")
    pane.send_keys("Hello, please respond with 'test1 ok'", enter=True)
    time.sleep(8)

    # Test 2: Bash tool call (triggers PreToolUse, PostToolUse)
    print("  2️⃣  Triggering Bash tool call...")
    pane.send_keys("Please run: echo 'test2'", enter=True)
    time.sleep(10)

    # Test 3: Check what hooks fired
    print("  3️⃣  Waiting for responses to complete...")
    time.sleep(5)


def generate_report(claude_version):
    """Generate test report."""
    hooks_fired = read_hook_log()

    print("\n" + "=" * 70)
    print(f"Claude Code Hooks Test Report - v{claude_version}")
    print(f"Test Time: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    print("=" * 70)

    print(f"\n📊 Results: {len(set(h['hook'] for h in hooks_fired))}/{len(ALL_HOOKS)} hooks fired\n")

    # Show which hooks fired
    fired_hooks = set(h['hook'] for h in hooks_fired)

    for hook_name in ALL_HOOKS:
        status = "✅" if hook_name in fired_hooks else "❌"
        count = len([h for h in hooks_fired if h['hook'] == hook_name])
        print(f"  {status} {hook_name:<20} {'(fired ' + str(count) + 'x)' if count > 0 else '(not fired)'}")

    # Show timeline
    if hooks_fired:
        print("\n⏱️  Timeline:")
        for entry in hooks_fired:
            print(f"  {entry['time']} - {entry['hook']}")

    print("\n" + "=" * 70)

    return len(fired_hooks)


def main():
    print("🧪 Claude Code Hooks Test Suite")
    print("=" * 70)

    # Get Claude version
    result = subprocess.run(['claude', '--version'], capture_output=True, text=True)
    claude_version = result.stdout.strip().split()[0] if result.stdout else "unknown"
    print(f"📦 Claude Code version: {claude_version}\n")

    # Clean up
    if HOOK_LOG.exists():
        HOOK_LOG.unlink()
        print("🧹 Cleaned old hook log\n")

    # Setup
    create_settings_with_all_hooks()

    # Start session
    server, session, pane = start_test_session()

    # Run tests
    run_test_sequence(pane)

    # Generate report
    working_hooks = generate_report(claude_version)

    # Cleanup
    print(f"\n🗑️  Cleaning up...")
    session.kill()

    print(f"\n✨ Test complete! {working_hooks}/{len(ALL_HOOKS)} hooks are working.")
    print(f"📄 Full log available at: {HOOK_LOG}\n")


if __name__ == "__main__":
    main()
