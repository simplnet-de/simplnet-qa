# SimplNet QA Infrastructure

**Version:** 1.0
**Status:** Development
**Maintainer:** Quinn (QA Engineer)

---

## 🎯 Overview

SimplNet QA Infrastructure provides comprehensive testing and simulation capabilities for the SimplNet telecommunications platform. This repository contains:

- **API Simulators (Stubs):** Realistic simulations of external APIs (TAL, WITA, GoCardless)
- **E2E Tests:** End-to-end browser tests using Playwright
- **Performance Tests:** Load and performance testing infrastructure
- **Test Data:** Shared test fixtures and seed data

## 📁 Repository Structure

```
simplnet-qa/
├── stub-server/          # Phoenix app with API simulators
│   ├── lib/
│   │   ├── stubs/
│   │   │   ├── framework/      # Generic stub framework
│   │   │   ├── availability/   # TAL Availability Check stub
│   │   │   ├── wita/          # WITA Order Management stub
│   │   │   └── payment/       # GoCardless Payment stub
│   │   └── stubs_web/         # Admin UI (Phoenix LiveView)
│   ├── test/
│   └── README.md
│
├── e2e-tests/            # Playwright E2E tests (future)
│   ├── tests/
│   │   ├── journey-j03/   # Browse & Select Product tests
│   │   ├── journey-j04/   # Order Process tests
│   │   └── journey-j05/   # Account Management tests
│   └── README.md
│
├── performance/          # k6 / Artillery tests (future)
│   ├── scripts/
│   └── README.md
│
├── test-data/           # Shared test fixtures
│   ├── addresses.json   # Test addresses with PLZ
│   ├── customers.json   # Test customer data
│   └── products.json    # Test product catalog
│
├── docker-compose.yml   # Local development environment
├── Taskfile.yml        # Common development tasks
└── README.md           # This file
```

## 🚀 Quick Start

### Prerequisites

- **Elixir:** 1.17+
- **Phoenix:** 1.7+
- **PostgreSQL:** 16+
- **Docker & Docker Compose**
- **Task:** (go-task/task for Taskfile)

### 1. Start Stub Server

```bash
# Using Docker Compose (recommended)
docker compose up

# Or manually
cd stub-server
mix deps.get
mix ecto.create
mix ecto.migrate
mix phx.server
```

**Access:**
- API Endpoint: http://localhost:4001
- Admin UI: http://localhost:4002

### 2. Run E2E Tests (future)

```bash
cd e2e-tests
npm install
npx playwright test
```

### 3. Run Performance Tests (future)

```bash
cd performance
k6 run scripts/load-test.js
```

## 🧪 API Simulators (Stub Server)

### Generic Framework (R-STUB-001.1)

Reusable components for all stubs:

- **TimingEngine:** Normal distribution delays (configurable min/mean/max)
- **StateManager:** Ash Resource-based state tracking
- **ConfigManager:** Runtime configuration (scenarios, probabilities)
- **WebhookSender:** Async webhook delivery with Oban + exponential backoff
- **Admin UI:** Phoenix LiveView dashboard for configuration

### TAL Availability Check Stub (R-STUB-002.1)

Simulates Deutsche Telekom TAL API for availability checks:

- **Endpoint:** `POST /api/availability/check`
- **Response Time:** <2s
- **Features:**
  - PLZ-based technology mapping (ADSL/VDSL/FTTH)
  - LineID generation
  - Configurable availability scenarios (Express/Normal/Slow)
  - Caching (24h prod, 5min dev)

**Documentation:** [R-STUB-002.1](../simplnet-docs/Requirements/Modules/STUB/requirements/R-STUB-002.1.md)

### WITA Order Management Stub (R-STUB-003.1)

Simulates WITA ordering process with multi-stage workflow:

- **Endpoint:** `POST /api/wita/order`
- **Workflow:**
  1. ABM-V (sync, 200-800ms) → Validation
  2. ABM (webhook, 5-30min) → Order confirmation
  3. ERLM (webhook, 1-7 days) → Activation
  4. ABBM (webhook, occasional) → Rejection
- **Features:**
  - State machine with Ash Resources
  - Oban workers for async stages
  - Webhook delivery with retry (exponential backoff)
  - Configurable scenarios (success rate, timing)

**Documentation:** [R-STUB-003.1](../simplnet-docs/Requirements/Modules/STUB/requirements/R-STUB-003.1.md)

### GoCardless Payment Stub (R-STUB-004.1)

Simulates GoCardless SEPA Direct Debit API:

- **Endpoints:**
  - `POST /api/mandates` → Create mandate
  - `GET /api/mandates/:id` → Get mandate status
  - `POST /api/payments` → Create payment
  - `GET /api/payments/:id` → Get payment status
- **Features:**
  - Mandate lifecycle (pending → submitted → active, 3-5 business days)
  - Payment collection (1-3 business days)
  - Failure scenarios (8% payment failure, 5% mandate failure)
  - Business day calculation (excludes weekends/holidays)
  - IBAN validation
  - Webhook events

**Documentation:** [R-STUB-004.1](../simplnet-docs/Requirements/Modules/STUB/requirements/R-STUB-004.1.md)

## 🔧 Development Tasks

We use [Task](https://taskfile.dev) for common operations:

```bash
task --list                  # Show all available tasks

# Stub Server
task stub:start             # Start stub server
task stub:test              # Run stub tests
task stub:reset             # Reset database

# E2E Tests (future)
task e2e:install            # Install Playwright
task e2e:test               # Run all E2E tests
task e2e:ui                 # Open Playwright UI

# Performance Tests (future)
task perf:load              # Run load test
task perf:stress            # Run stress test
```

## 🐳 Docker Compose

The `docker-compose.yml` provides a complete local environment:

- **stub-server:** Phoenix app on ports 4001 (API) + 4002 (Admin UI)
- **postgres:** PostgreSQL 16 for stub state
- **loki:** Log aggregation (optional, for observability)
- **prometheus:** Metrics collection (optional, for observability)

```bash
docker compose up              # Start all services
docker compose up stub-server  # Start only stub server
docker compose logs -f         # Follow logs
docker compose down            # Stop all services
```

## 🔗 Integration with SimplNet Core

SimplNet Core uses **adapter pattern** to switch between stub and real APIs:

### Development (config/dev.exs)

```elixir
config :simplnet_core, :adapters,
  availability: SimplNet.Adapters.AvailabilityStub,
  wita: SimplNet.Adapters.WITAStub,
  payment: SimplNet.Adapters.PaymentStub

config :simplnet_core, :stub_base_url, "http://localhost:4001"
```

### Production (config/prod.exs)

```elixir
config :simplnet_core, :adapters,
  availability: SimplNet.Adapters.TALReal,
  wita: SimplNet.Adapters.WITAReal,
  payment: SimplNet.Adapters.GoCardlessReal
```

**See:** [ADR-054: Standalone Stub Server](../simplnet-docs/Project/ADRs.md#adr-054)

## 📊 Admin UI

The Admin UI (http://localhost:4002) provides:

- **Configuration:** Adjust timing, scenarios, probabilities in real-time
- **Workflow Monitoring:** View active orders, mandates, payments
- **Manual Control:** Force next stage, cancel workflows
- **Metrics Dashboard:** Request rates, response times, success rates
- **Request Logs:** Inspect all incoming requests and responses

## 🧪 Test Scenarios

### Express Scenario (90% success, fast)

- TAL: <500ms, high availability
- WITA: ABM in 5min, ERLM in 1 day
- Payment: Mandate active in 3 days, payment collected in 1 day

### Normal Scenario (95% success, realistic)

- TAL: 500-1500ms, normal availability
- WITA: ABM in 5-30min, ERLM in 1-7 days
- Payment: Mandate active in 3-5 days, payment collected in 1-3 days

### Slow Scenario (80% success, edge cases)

- TAL: 1500-3000ms, limited availability
- WITA: ABM in 30min-2h, ERLM in 7-14 days, occasional ABBM
- Payment: 8% payment failures, 5% mandate failures

**Switch scenarios via Admin UI or API calls.**

## 📚 Documentation

- **Requirements:** [SimplNet Docs - STUB Module](../simplnet-docs/Requirements/Modules/STUB/)
- **Technical Designs:** [SimplNet Docs - Designs/Stubs](../simplnet-docs/Technical/Designs/Stubs/)
- **Architecture Decision:** [ADR-054](../simplnet-docs/Project/ADRs.md#adr-054)
- **System Architecture:** [SimplNet Architecture](../simplnet-docs/Technical/Architecture/system-architecture.md)

## 🚦 Status

**Current Phase:** Initial Setup (SN-6)

| Component | Status | Progress |
|-----------|--------|----------|
| Repository Setup | ✅ Complete | 100% |
| Generic Framework | 🔄 In Progress | 0% |
| TAL Stub | ⏳ Pending | 0% |
| WITA Stub | ⏳ Pending | 0% |
| Payment Stub | ⏳ Pending | 0% |
| E2E Tests | ⏳ Future | 0% |
| Performance Tests | ⏳ Future | 0% |

**Related Beads Tasks:**
- SN-6: Create simplnet-qa Repository (in progress)
- SN-7: Implement Generic Stub Framework
- SN-8: Implement TAL Availability Stub
- SN-9: Implement WITA Simulator
- SN-10: Implement GoCardless Payment Stub

## 🤝 Contributing

This repository is maintained by Quinn (QA Engineer) as part of the SimplNet development workflow. All changes should follow the AI Instructions in [simplnet-docs/AI-Instructions/](../simplnet-docs/AI-Instructions/).

## 📄 License

Internal SimplNet project - not for external distribution.

---

**Last Updated:** 2025-10-15
**Maintained By:** Quinn (QA Engineer)
