# CLAUDE.md — Nora Project Context

> This file is read by Claude Code at the start of every session.
> It provides the essential context needed to work on this project effectively.

## Project Overview

Nora is a semi-autonomous, multi-user family assistant built with Elixir/Phoenix on the BEAM. She helps busy households manage scheduling, tasks, email triage, meal planning, family coordination, health tracking, finances, social obligations, and daily routines.

Nora is open source (AGPL), configurable (name, personality, integrations), and designed to run anywhere (VPS, home server, or Raspberry Pi).

## Key Design Principles

1. **Semi-autonomous:** Nora proposes actions, humans approve before execution
2. **Multi-user:** Equal-access household members with independent SMS channels
3. **Three-tier privacy:** Data is shared, private, or strategically surfaced (e.g., health appointment → "appointment" on shared calendar)
4. **Agent-per-domain:** Each concern is an independent supervised GenServer
5. **LLM-flexible:** Provider-agnostic LLM layer behind an Elixir behaviour
6. **TDD:** Tests are written before implementation. Always.

## Documentation Map

| File | Purpose |
|------|---------|
| `CLAUDE.md` | This file — project context for Claude Code |
| `docs/DESIGN_SPEC.md` | Full design specification (v2.0) — the source of truth for features, architecture, and decisions |
| `TODO.md` | Step-by-step implementation plan with requirements and testing criteria per step |
| `docs/ARCHITECTURE.md` | Technical architecture — module structure, supervision tree, data flow, behaviours |
| `docs/CONVENTIONS.md` | Elixir coding standards, naming patterns, testing expectations |
| `docs/SETUP.md` | Development environment setup guide |

**When in doubt about what to build or how, check `docs/DESIGN_SPEC.md` and `TODO.md` first.**

## Tech Stack

- **Language:** Elixir 1.20.0-rc.2-otp-28 / OTP 28.4
- **Web:** Phoenix 1.8+ with LiveView 1.1+
- **Database:** SQLite via `ecto_sqlite3`
- **Background jobs:** Oban
- **HTTP client:** Req
- **SMS:** Twilio
- **Transcription:** OpenAI Whisper API (local faster-whisper via Pythonx planned for later)
- **LLM:** Provider-agnostic (Anthropic, OpenAI, or local via Ollama)
- **Python interop:** Pythonx (for future local transcription)
- **Testing:** ExUnit + Mox (unit/integration), Playwright (E2E/QA)
- **Code quality:** Credo (strict), mix format

## Module Organization

Nora uses domain-grouped module naming:

```
lib/nora/
├── accounts/              # User auth, profiles, OAuth tokens
│   ├── user.ex
│   └── accounts.ex        # Context module
├── calendar/              # Google Calendar integration
│   ├── agent.ex           # GenServer
│   ├── schema.ex          # Ecto schema (events)
│   └── sync.ex            # Google Calendar sync logic
├── tasks/                 # Todoist + Asana integration
│   ├── agent.ex
│   ├── schema.ex
│   └── router.ex          # Smart routing (personal vs work)
├── email/                 # Gmail read-only integration
│   ├── agent.ex
│   ├── schema.ex
│   ├── triage.ex          # Tier classification
│   └── vip.ex             # VIP sender management
├── meals/                 # Meal planning + grocery
│   ├── agent.ex
│   ├── meal_schema.ex
│   └── grocery_schema.ex
├── family/                # Family coordination
│   ├── agent.ex
│   ├── member_schema.ex
│   └── activity_schema.ex
├── health/                # Health & wellness
│   ├── agent.ex
│   └── schema.ex
├── finance/               # Bills & subscriptions
│   ├── agent.ex
│   ├── bill_schema.ex
│   └── subscription_schema.ex
├── social/                # Birthdays, RSVPs, gifts
│   ├── agent.ex
│   ├── contact_schema.ex
│   ├── gift_schema.ex
│   └── rsvp_schema.ex
├── routines/              # Routines & habits
│   ├── agent.ex
│   ├── routine_schema.ex
│   └── habit_schema.ex
├── orchestrator/          # Central routing & intent parsing
│   ├── orchestrator.ex    # GenServer
│   ├── intent.ex          # Intent struct
│   └── router.ex          # Domain routing logic
├── privacy/               # Three-tier privacy engine
│   ├── engine.ex          # GenServer
│   └── rules.ex           # Default + custom rules
├── approval/              # Approval manager
│   ├── manager.ex         # GenServer
│   └── schema.ex
├── life_admin/            # Cross-agent obligation tracker
│   ├── queue.ex
│   └── schema.ex
├── intelligence/          # Learning engine
│   ├── learning_engine.ex
│   ├── preferences.ex
│   └── patterns.ex
├── llm/                   # LLM provider abstraction
│   ├── provider.ex        # Behaviour definition
│   ├── anthropic.ex
│   ├── openai.ex
│   ├── ollama.ex
│   └── mock.ex            # For testing
├── channels/              # Input/output channels
│   ├── sms.ex             # Twilio integration
│   └── transcription.ex   # Whisper API
├── services/              # Shared services
│   ├── weather.ex         # Weather GenServer
│   └── briefing.ex        # Morning briefing (Oban worker)
└── config.ex              # App-wide config helpers

lib/nora_web/
├── controllers/
│   ├── api/
│   │   └── message_controller.ex   # iPhone Shortcut API
│   └── webhooks/
│       └── twilio_controller.ex     # Twilio inbound SMS
├── live/
│   ├── dashboard_live.ex            # Main authenticated dashboard
│   ├── home_dashboard_live.ex       # Raspberry Pi / TV display (no auth)
│   └── components/                  # Shared LiveView components
└── router.ex
```

## Coding Standards (Summary)

Full details in `docs/CONVENTIONS.md`. The essentials:

- **TDD:** Write tests first, then implement. Every PR must include tests.
- **Documentation:** `@moduledoc` on every module, `@doc` on every public function, `@spec` on every public function.
- **Error handling:** Mix of `{:ok, result}` / `{:error, reason}` tuples and raising where appropriate. Use tuples for expected failures, raise for unexpected/programmer errors.
- **Pipes:** Always use pipes when chaining 2+ operations.
- **Formatting:** `mix format` enforced. No exceptions.
- **Credo:** Strict mode. All warnings must be resolved.
- **GenServer conventions:** Each agent implements a clean public API that hides the GenServer calls. Callers never use `GenServer.call` directly.
- **Behaviours:** Define behaviours for all pluggable interfaces (LLM providers, transcription providers, SMS providers).

## Key Architectural Decisions

1. **SQLite, not Postgres.** Single-node deployment, simple, no external dependencies.
2. **Oban for all scheduled work.** Morning briefings, email polling, sync jobs, nudge scheduling, pattern analysis.
3. **ETS for conversation context.** Fast, in-memory, per-user conversation history for multi-turn LLM interactions.
4. **Phoenix PubSub for real-time updates.** All agent state changes broadcast to LiveView dashboards.
5. **Twilio for SMS, not iMessage.** Reliable, supports multi-user, Nora can initiate conversations.
6. **OpenAI Whisper API for transcription.** Start simple, add local faster-whisper later.
7. **Privacy Engine as a cross-cutting concern.** Every data access and every response passes through it.

## Build Order

Follow `TODO.md` strictly. The layers are:

1. **Foundation** — Phoenix app, auth, schemas, LLM, Orchestrator, Twilio, API endpoint, dashboard shell
2. **Core Agents** — Privacy Engine, Approval Manager, Calendar Agent, Task Agent, Orchestrator routing
3. **Email + Family + Meals** — Email Agent, Family Coordinator, Meal Planner, Briefing Agent, LifeAdmin Queue
4. **Life Management** — Health, Finance, Social, Routines, Weather, full LiveView dashboard
5. **Intelligence + Home Display** — Transcription, Learning Engine, Home display, open source prep

**Do not skip ahead.** Each layer builds on the previous one.

## Resolved Decisions (Quick Reference)

- **Approval timeout:** 8 hours
- **Email polling:** Every 5 minutes
- **Reply tracking nudge:** After 3 days
- **Habit backoff:** After 5 consecutive ignores
- **License:** AGPL
- **Home display auth:** None (local network only, shared data only)
- **Transcription:** OpenAI Whisper API first, local later
- **Hosting:** Deferred — architecture is deployment-agnostic
- **Dietary constraints:** Collected per-family-member in setup wizard
- **Morning briefing times:** Per-user, collected in setup wizard
- **VIP sender categories:** Boss, school, spouse, close family, key clients — collected in setup wizard

## Common Commands

```bash
# Development
mix setup              # Install deps, create DB, run migrations
mix phx.server         # Start dev server
mix test               # Run all tests
mix test --only wip    # Run work-in-progress tests
mix credo --strict     # Check code quality
mix format --check-formatted  # Check formatting
mix dialyzer           # Type checking (if configured)

# E2E / QA tests (Playwright)
npx playwright install # Install browsers (first time only)
npx playwright test    # Run all Playwright tests
npx playwright test qa/dashboard  # Run tests for a specific area
npx playwright test --headed      # Run with visible browser

# Database
mix ecto.create        # Create database
mix ecto.migrate       # Run migrations
mix ecto.rollback      # Rollback last migration
mix ecto.reset         # Drop, create, migrate

# Code generation
mix phx.gen.auth       # Auth scaffolding (Layer 1)
mix phx.gen.live       # LiveView scaffolding
```

## Working on a TODO Item

When starting work on a TODO item from `TODO.md`:

1. Read the full TODO item including Context, Requirements, and Testing
2. Write the tests first (TDD)
3. Implement to make tests pass
4. Add `@moduledoc`, `@doc`, and `@spec` to all new modules and public functions
5. Run `mix format`, `mix credo --strict`, `mix test`
6. If the step has user-facing UI (marked with **Playwright** in TODO.md), add E2E tests in `qa/` using Playwright headless
7. Check the box in `TODO.md`
8. Commit all changes with the TODO number in the message: `[2.1] Add Privacy Engine with three-tier model`

## Things to Watch Out For

- **Privacy:** Always check if data should be filtered through the Privacy Engine before returning to a user
- **Multi-user:** Never assume a single user. Always pass `user_id` through the system.
- **Approval flow:** Agents propose actions, they don't execute directly. Everything goes through ApprovalManager.
- **Configurable name:** Use `Nora.Config.assistant_name()` instead of hardcoding "Nora" in user-facing strings
- **SMS formatting:** Keep SMS concise. Twilio has a 1600 character limit per message.
- **Test isolation:** Use Mox for all external service calls (Twilio, Google, Todoist, Asana, LLM, Weather API)

Now load @AGENTS.md for additional guidelines
