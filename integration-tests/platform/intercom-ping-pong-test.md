# Intercom Ping-Pong Integration Test

**Test Type:** Integration Test
**Component:** SimplNet Platform - Intercom System
**Version:** 1.0
**Date:** 2025-10-27

---

## Purpose

This test validates the complete Intercom system architecture with:
- Database persistence for messages
- Notification-only delivery via tmux
- Explicit message retrieval via MCP Tools
- Proper read status tracking

## Architecture Under Test

### Components

1. **MCP Tools:**
   - `intercom_notify(from_persona, to_persona, message)` - Send notification
   - `check_intercom(persona)` - Retrieve messages from inbox

2. **Database:**
   - `intercom_messages` table - Stores all messages with status
   - `intercom_inbox` view - Provides unread message queries

3. **Intercom System:**
   - `IntercomSystem.send_notification()` - Saves to DB, sends tmux notification
   - `IntercomSystem.get_messages()` - Retrieves messages from DB
   - Pane detection (supports both sessions and panes mode)

4. **REST API:**
   - `POST /intercom/notify` - Send notification
   - `GET /intercom/inbox/{persona}` - Get inbox
   - `POST /intercom/mark-read/{persona}` - Mark all as read

### Flow

```
Sender (Pat)                    Platform Server                 Recipient (Theo)
     |                                |                                |
     | intercom_notify()              |                                |
     |------------------------------->|                                |
     |                                | 1. Save to DB                  |
     |                                | 2. Find tmux pane              |
     |                                | 3. Send notification only      |
     |                                |------------------------------->|
     |                                |   "📨 Intercom from pat"       |
     | ✅ Success                      |                                |
     |<-------------------------------|                                |
     |                                |                                |
     |                                |      check_intercom()          |
     |                                |<-------------------------------|
     |                                | 4. Retrieve from DB            |
     |                                | 5. Mark as read                |
     |                                |------------------------------->|
     |                                |   Full message content         |
```

---

## Test Scenario: Ping-Pong Game

### Overview

This test uses the E2E test procedure documented in:
`/Users/jens/simplnet-de/simplnet-qa/e2e-tests/platform/intercom-ping-pong-test.md`

Two AI personas (Pat and Theo) exchange messages while we validate the underlying system behavior.

### Prerequisites

1. **SimplNet Platform Server running:**
   ```bash
   cd /Users/jens/simplnet-de/simplnet-platform
   python3 servers/platform_server.py
   ```
   Server should be running on http://localhost:8765

2. **Tmux session with panes:**
   ```bash
   # Launch team (creates "simplnet-team" session with 8 panes)
   /Users/jens/simplnet-de/simplnet-platform/scripts/launch-team.sh
   ```

   Pane mapping:
   - Pane 0: Pat
   - Pane 1: Theo
   - Pane 2: Alex
   - (etc.)

3. **Claude CLI sessions active:**
   - Pat running in pane 0
   - Theo running in pane 1

4. **Database accessible:**
   ```bash
   sqlite3 /tmp/simplnet-platform.db
   ```

### System Behavior to Validate

While personas execute the E2E test, validate these system behaviors:

#### 1. MCP Tool → Platform Server Flow

When Pat calls `intercom_notify`:
```
Claude CLI (Pat)
  → MCP Server (stdio transport)
  → Platform Server (HTTP POST /intercom/notify)
  → IntercomSystem.send_notification()
```

**Validation:**
- Check platform server logs for `POST /intercom/notify`
- Verify HTTP 200 response
- Check MCP tool returns success

#### 2. Database Persistence

Each `send_notification()` should:
```python
# 1. Save to database FIRST
message_id = self.db.save_intercom_message(from_persona, to_persona, message)

# 2. Then attempt delivery
```

**Validation:**
```sql
-- Message should exist in DB immediately after send
SELECT * FROM intercom_messages WHERE id = <message_id>;

-- Status should be 'unread'
SELECT status FROM intercom_messages WHERE id = <message_id>;
```

#### 3. Tmux Notification Delivery

System should:
```python
# Find target pane using dual-mode detection
target = self._find_persona_pane(to_persona)

# Send NOTIFICATION ONLY (not full message!)
notification = f"📨 Intercom notification from {from_persona} (use check_intercom to read)"
pane.send_keys(notification, enter=False)
```

**Validation:**
- Monitor tmux pane activity: `tmux capture-pane -p -t simplnet-team:0.1`
- Should see ONLY: `📨 Intercom notification from pat (use check_intercom to read)`
- Should NOT see: Full message content like "ping 1"

#### 4. Message Retrieval

When Theo calls `check_intercom`:
```
Claude CLI (Theo)
  → MCP Server
  → Platform Server (GET /intercom/inbox/theo)
  → IntercomSystem.get_messages()
  → Database query
  → Returns full message content
```

**Validation:**
```sql
-- Before check_intercom: status='unread'
SELECT status, read_at FROM intercom_messages WHERE to_persona='theo';

-- After check_intercom: status='read', read_at is set
SELECT status, read_at FROM intercom_messages WHERE to_persona='theo';
```

#### 5. Idle State Handling

System checks idle file before delivery:
```python
idle_file = f"/tmp/simplnet-idle-{to_persona}"

if not os.path.exists(idle_file):
    return APIResult(status="error", error_code="PERSONA_BUSY")

# Remove idle marker (with race condition protection)
try:
    os.remove(idle_file)
except FileNotFoundError:
    return APIResult(error_code="RACE_CONDITION_BUSY")
```

**Validation:**
- Check `/tmp/simplnet-idle-theo` exists before send
- File removed after successful delivery
- Persona becomes BUSY until they respond

### Expected System Behavior

✅ **Correct Implementation:**
- Each message saved to DB before tmux notification
- Tmux receives notification-only (no message content)
- Recipient explicitly retrieves via `check_intercom()`
- Database tracks read status and timestamps
- Idle state managed correctly
- No race conditions

❌ **Incorrect (Old Behavior):**
- Full message text injected via tmux
- No database persistence
- No explicit retrieval step
- No read status tracking
- Bypasses proper MCP Tool architecture

---

## Validation Criteria

### 1. Database Persistence

After test completion, check database:

```bash
sqlite3 /tmp/simplnet-platform.db
```

```sql
-- Should show 20 messages (10 ping + 10 pong)
SELECT COUNT(*) FROM intercom_messages;

-- Should show all messages with correct sender/recipient
SELECT id, from_persona, to_persona, message, status,
       datetime(created_at) as created,
       datetime(read_at) as read
FROM intercom_messages
ORDER BY created_at;

-- All messages should be marked as read
SELECT status, COUNT(*) FROM intercom_messages GROUP BY status;
```

Expected output:
```
status   | count
---------|------
read     | 20
```

### 2. Notification Content

Monitor tmux send-keys activity (can check tmux history):

```bash
# Capture pane history for Theo
tmux capture-pane -p -t simplnet-team:0.1 | grep "Intercom"
```

Should see ONLY notifications like:
```
📨 Intercom notification from pat (use check_intercom to read)
📨 Intercom notification from theo (use check_intercom to read)
```

Should NOT see full message content like:
```
❌ WRONG: "ping 1"
❌ WRONG: "pong 3"
```

### 3. MCP Tool Usage

Both personas should:
- Call `intercom_notify()` to send (10 times each)
- Call `check_intercom()` to read (10 times each)
- Never see full message content in tmux notification

### 4. Timing and Idle State

- Messages should only be delivered when recipient is IDLE
- If recipient is BUSY, platform returns error and message is queued
- No race conditions on idle file removal

---

## Common Issues

### Issue 1: "PERSONA_BUSY" Error

**Symptom:** Platform returns `{"error": "theo is BUSY"}`

**Cause:** Recipient is actively processing (no `/tmp/simplnet-idle-theo` file)

**Solution:** Wait for recipient to become IDLE, or check DeferredQueue for automatic retry

### Issue 2: No Tmux Notification Received

**Symptom:** Sender gets success but recipient sees nothing

**Possible Causes:**
1. Wrong pane index mapping (check `_find_persona_pane()`)
2. Tmux session name mismatch (should be "simplnet-team")
3. libtmux send_keys failed

**Debug:**
```bash
# Check if session exists
tmux list-sessions | grep simplnet-team

# Check pane count
tmux list-panes -t simplnet-team -F "#{pane_index}: #{pane_pid}"

# Manually send test notification
tmux send-keys -t simplnet-team:0.1 "TEST NOTIFICATION" Enter
```

### Issue 3: Messages Not in Database

**Symptom:** `check_intercom()` returns empty list

**Possible Causes:**
1. Database file permissions
2. WAL mode not enabled
3. Wrong persona name

**Debug:**
```bash
# Check database file
ls -la /tmp/simplnet-platform.db*

# Query directly
sqlite3 /tmp/simplnet-platform.db "SELECT * FROM intercom_messages;"
```

---

## Success Metrics

After a successful test run:

- ✅ 20 messages in database (10 ping + 10 pong)
- ✅ All messages marked as `status='read'`
- ✅ Both personas used MCP Tools (no direct API calls)
- ✅ No full message content leaked into tmux
- ✅ All notifications delivered successfully
- ✅ Rally completed to "pong 10"

---

## Related Documentation

- **Intercom System:** `/Users/jens/simplnet-de/simplnet-platform/platform_core/collaboration/intercom.py`
- **MCP Server:** `/Users/jens/simplnet-de/simplnet-platform/servers/mcp_server.py`
- **Database Schema:** `/Users/jens/simplnet-de/simplnet-platform/platform_core/shared/db_schema.sql`
- **Platform Architecture:** `/Users/jens/simplnet-de/simplnet-docs/Technical/Architecture/simplnet-platform-architecture.md`

---

## Test History

| Date | Tester | Result | Notes |
|------|--------|--------|-------|
| 2025-10-27 | Pat & Theo | ⏳ Pending | Initial test documentation |

---

**Maintained By:** Quinn (QA Engineer)
**Version:** 1.0
