# SimplNet Integration Tests

**Version:** 1.0
**Maintainer:** Quinn (QA Engineer)

---

## Overview

This directory contains integration tests for SimplNet Platform components that require multi-system coordination.

Unlike unit tests (which test isolated components) or E2E tests (which test user journeys), integration tests validate:

- **Inter-process communication** (MCP Tools, REST APIs)
- **Multi-agent coordination** (AI personas working together)
- **Database persistence** across components
- **Tmux integration** for real-time messaging
- **System boundaries** (platform server + Claude CLI + tmux)

---

## Test Categories

### 1. Platform Integration Tests (`platform/`)

Tests for SimplNet Platform infrastructure:

- **Intercom System:** Real-time messaging between AI personas
- **Messaging System:** Async message inbox and handoffs
- **Session Management:** Workspace creation and tracking
- **MCP Tools:** Tool invocation and response handling

#### Available Tests:

- **[Intercom Ping-Pong Test](platform/intercom-ping-pong-test.md)**: Validates complete intercom flow with database persistence and notification-only delivery

### 2. API Integration Tests (`api/`) - Future

Tests for external API integrations:

- TAL Availability Check flow
- WITA Order Management workflow
- GoCardless Payment processing

### 3. Multi-Agent Tests (`multi-agent/`) - Future

Tests for AI persona collaboration:

- Feature development workflow (Pat → Alex → Theo → Dana → Quinn)
- Review request handling
- Blocker escalation
- Planning gate approvals

---

## Running Integration Tests

### Prerequisites

1. **SimplNet Platform Server running:**
   ```bash
   cd /Users/jens/simplnet-de/simplnet-platform
   python3 servers/platform_server.py
   ```

2. **Tmux session(s) active:**
   ```bash
   # Launch full team (8 panes in one session)
   /Users/jens/simplnet-de/simplnet-platform/scripts/launch-team.sh

   # Or launch individual personas
   /Users/jens/simplnet-de/simplnet-platform/scripts/launch-persona.sh pat
   ```

3. **Claude CLI configured:**
   - MCP server enabled in `~/.config/claude/config.json`
   - Personas loaded with correct system prompts
   - Working directory set to appropriate repo

### Manual Test Execution

Integration tests are currently **manual** (AI personas follow documented procedures).

Example workflow:

1. Read test documentation (e.g., `intercom-ping-pong-test.md`)
2. Execute test steps in appropriate Claude CLI sessions
3. Validate results using provided SQL queries and checks
4. Document results in test history table

### Future: Automated Integration Tests

Planned automation using:

- **Python scripts** to invoke MCP Tools programmatically
- **pytest** for test orchestration
- **Database fixtures** for setup/teardown
- **Tmux capture** for validation
- **CI/CD integration** for continuous testing

---

## Test Documentation Format

Each integration test should include:

1. **Purpose:** What is being tested and why
2. **Architecture Under Test:** Components, flows, and diagrams
3. **Prerequisites:** Required services, sessions, and state
4. **Test Steps:** Detailed procedure for execution
5. **Expected Behavior:** What should happen (✅ correct / ❌ incorrect)
6. **Validation Criteria:** How to verify success (SQL queries, checks)
7. **Common Issues:** Known problems and debugging steps
8. **Success Metrics:** Quantitative pass/fail criteria
9. **Test History:** Table of test runs and results

---

## Directory Structure

```
integration-tests/
├── README.md                    # This file
├── platform/                    # Platform infrastructure tests
│   ├── intercom-ping-pong-test.md
│   ├── messaging-handoff-test.md (future)
│   └── session-workflow-test.md (future)
├── api/                         # External API integration tests (future)
│   ├── tal-availability-flow.md
│   ├── wita-order-workflow.md
│   └── gocardless-payment-flow.md
└── multi-agent/                 # Multi-persona collaboration tests (future)
    ├── feature-development-flow.md
    └── review-workflow.md
```

---

## Contributing

When adding a new integration test:

1. **Create test documentation** in appropriate directory
2. **Follow format** outlined above
3. **Include validation queries** (SQL, API calls, etc.)
4. **Document common issues** encountered during development
5. **Update this README** with new test reference
6. **Run test manually** at least once before committing
7. **Update test history** table with results

---

## Related Documentation

- **SimplNet QA Infrastructure:** [../README.md](../README.md)
- **Platform Architecture:** [../../simplnet-docs/Technical/Architecture/simplnet-platform-architecture.md](../../simplnet-docs/Technical/Architecture/simplnet-platform-architecture.md)
- **MCP Integration:** [../../simplnet-docs/Technical/Architecture/mcp-integration.md](../../simplnet-docs/Technical/Architecture/mcp-integration.md)
- **AI Instructions:** [../../simplnet-docs/AI-Instructions/](../../simplnet-docs/AI-Instructions/)

---

**Last Updated:** 2025-10-27
**Maintained By:** Quinn (QA Engineer)
