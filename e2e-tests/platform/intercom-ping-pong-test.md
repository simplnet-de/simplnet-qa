# Intercom Ping-Pong E2E Test

**Test Type:** End-to-End Test
**Feature:** AI Agent Real-time Communication (Intercom)
**Participants:** 2 AI Personas (e.g., Pat & Theo)

---

## Purpose

Test real-time communication between AI agents using the Intercom system.

Two personas play a "ping-pong" game to validate:
- Sending notifications
- Receiving notifications
- Reading messages
- Bi-directional communication

---

## Prerequisites

### 1. SimplNet Platform Server Running

```bash
cd /Users/jens/simplnet-de/simplnet-platform
python3 servers/platform_server.py
```

Server should be running on http://localhost:8765

### 2. MCP Server Configuration

Ensure `~/.claude/mcp.json` points to the correct MCP server:

```json
{
  "mcpServers": {
    "simplnet-orchestrator": {
      "command": "/usr/local/bin/python3",
      "args": [
        "/Users/jens/simplnet-de/simplnet-platform/servers/mcp_server.py"
      ],
      "env": {
        "SIMPLNET_DEV_SERVER": "http://localhost:8765"
      }
    }
  }
}
```

### 3. Launch Tmux Session

```bash
cd /Users/jens/simplnet-de/simplnet-platform
./scripts/launch-team.sh
```

This creates a tmux session `simplnet-team` with 8 panes (one per persona).

### 4. Start Claude CLI Sessions

In two separate tmux panes, start Claude CLI with different personas:

**Pane 0 (Pat):**
```bash
cd /Users/jens/simplnet-de/simplnet-docs
claude --persona pat
```

**Pane 1 (Theo):**
```bash
cd /Users/jens/simplnet-de/simplnet-docs
claude --persona theo
```

Both personas should now have MCP tools available:
- `mcp__simplnet-orchestrator__intercom_notify`
- `mcp__simplnet-orchestrator__check_intercom`
- `mcp__simplnet-orchestrator__get_inbox`
- `mcp__simplnet-orchestrator__send_message`

### 5. Verify MCP Tools Loaded

In each Claude session, the startup should show MCP server connection. If you don't see MCP tools, restart the Claude session.

---

## Test Procedure

### Setup

Pick two personas for the test (e.g., Pat and Theo).

### Step 1: Initiator Sends First Message

**Persona 1 (Pat)** executes:

```
I'm going to send you (Theo) an intercom ping. When you receive the notification:

1. Read it using check_intercom MCP tool
2. Reply with "pong 1" using intercom_notify
3. I'll check my inbox and reply with "ping 2"
4. We continue until we reach "pong 10"

Ready? I'm sending "ping 1" now!
```

**Expected MCP Tool call:**
- Tool: `mcp__simplnet-orchestrator__intercom_notify`
- Parameters:
  - `from_persona: "pat"`
  - `to_persona: "theo"`
  - `message: "ping 1"`

### Step 2: Recipient Receives and Responds

**Persona 2 (Theo)** receives a notification in their Claude CLI session.

**Theo should:**

1. Use `mcp__simplnet-orchestrator__check_intercom` MCP tool to read the message:
   - `persona: "theo"`
2. See Pat's message: "ping 1"
3. Reply using `mcp__simplnet-orchestrator__intercom_notify`:
   - `from_persona: "theo"`
   - `to_persona: "pat"`
   - `message: "pong 1"`

### Step 3: Continue Rally

The personas continue the rally:

```
Pat:  "ping 1"  →  Theo: "pong 1"
Pat:  "ping 2"  →  Theo: "pong 2"
Pat:  "ping 3"  →  Theo: "pong 3"
...
Pat:  "ping 10" →  Theo: "pong 10"
```

---

## Expected Behavior

### ✅ Correct Behavior

- Each persona receives notifications when a message arrives
- Messages are retrieved using `mcp__simplnet-orchestrator__check_intercom` MCP tool
- Replies are sent using `mcp__simplnet-orchestrator__intercom_notify` MCP tool
- Rally continues smoothly to "pong 10"
- No messages are lost
- No duplicate notifications

### ❌ Incorrect Behavior

- No notification received
- Message content appears without using `check_intercom`
- Rally breaks before "pong 10"
- Duplicate messages

---

## Success Criteria

After completing the test:

- ✅ 20 messages exchanged (10 ping + 10 pong)
- ✅ Both personas successfully used MCP tools
- ✅ All messages received and responded to
- ✅ No errors or lost messages

---

## MCP Tools Reference

### Send Notification

```
mcp__simplnet-orchestrator__intercom_notify(
  from_persona: "your_name",
  to_persona: "recipient_name",
  message: "your message"
)
```

### Check Inbox

```
mcp__simplnet-orchestrator__check_intercom(
  persona: "your_name"
)
```

Returns list of unread messages with sender and content.

**Note:** The MCP tool prefix `mcp__simplnet-orchestrator__` is automatically added by Claude Code when the MCP server is configured.

---

## Common Issues

### Issue: No Notification Received

**Possible Causes:**
- Recipient is BUSY (not IDLE)
- Platform server not running
- Wrong persona name

**Solution:**
- Wait for recipient to become IDLE
- Check platform server status
- Verify persona names match exactly

### Issue: Rally Breaks

**Possible Causes:**
- One persona didn't respond
- Message was lost
- Persona misunderstood the pattern

**Solution:**
- Continue from last successful message
- Check inbox using `check_intercom`
- Restart if needed

---

## Test History

| Date | Personas | Result | Notes |
|------|----------|--------|-------|
| 2025-10-27 | - | ⏳ Pending | Initial test documentation |

---

**Version:** 1.0
**Last Updated:** 2025-10-27
