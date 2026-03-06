# Development Setup

> Step-by-step guide to get Nora running locally for development.

---

## Prerequisites

### Required

| Tool | Version | Check |
|------|---------|-------|
| Erlang/OTP | 28.4 | `erl -version` |
| Elixir | 1.20.0-rc.2-otp-28 | `elixir --version` |
| Node.js | 20+ | `node --version` |
| SQLite3 | 3.35+ | `sqlite3 --version` |
| Git | 2.x | `git --version` |

### Recommended

| Tool | Purpose |
|------|---------|
| [asdf](https://asdf-vm.com/) or [mise](https://mise.jdx.dev/) | Version management for Erlang/Elixir/Node |
| [ngrok](https://ngrok.com/) | Tunnel for Twilio webhooks during local dev |
| [jq](https://jqlang.github.io/jq/) | JSON parsing in scripts |

### Installing Erlang + Elixir with asdf

```bash
asdf plugin add erlang
asdf plugin add elixir
asdf plugin add nodejs

asdf install erlang 28.4
asdf install elixir 1.20.0-rc.2-otp-28
asdf install nodejs 20.11.0

asdf global erlang 28.4
asdf global elixir 1.20.0-rc.2-otp-28
asdf global nodejs 20.11.0
```

Or with mise:

```bash
mise use erlang@28.4
mise use elixir@1.20.0-rc.2-otp-28
mise use node@20
```

---

## Getting Started

### 1. Clone and install dependencies

```bash
git clone https://github.com/your-org/nora.git
cd nora
mix setup
```

`mix setup` runs:
- `mix deps.get` — install Elixir dependencies
- `mix ecto.setup` — create database, run migrations, seed data
- `mix assets.setup` — install esbuild and tailwind for Phoenix asset pipeline

### 2. Configure environment variables

Copy the example env file and fill in your values:

```bash
cp .env.example .env
source .env
```

Required for Layer 1:

```bash
# LLM Provider (pick one)
export ANTHROPIC_API_KEY="sk-ant-..."
# or
export OPENAI_API_KEY="sk-..."

# Twilio
export TWILIO_ACCOUNT_SID="AC..."
export TWILIO_AUTH_TOKEN="..."
export TWILIO_PHONE_NUMBER="+1..."

# Secret key base (generate with: mix phx.gen.secret)
export SECRET_KEY_BASE="..."
```

Required for Layer 2+:

```bash
# Google OAuth (Calendar + Gmail)
export GOOGLE_CLIENT_ID="..."
export GOOGLE_CLIENT_SECRET="..."
export GOOGLE_REDIRECT_URI="http://localhost:4000/auth/google/callback"

# Todoist
export TODOIST_API_TOKEN="..."

# Asana
export ASANA_ACCESS_TOKEN="..."
```

Required for Layer 4+:

```bash
# Weather (pick one)
export OPENWEATHERMAP_API_KEY="..."
# or
export WEATHER_PROVIDER="nws"  # National Weather Service (free, no key)

# OpenAI Whisper (for transcription)
export OPENAI_API_KEY="sk-..."  # Same as above if using OpenAI for LLM
```

### 3. Start the development server

```bash
mix phx.server
```

Or with an interactive shell:

```bash
iex -S mix phx.server
```

The app will be available at:
- **Dashboard:** http://localhost:4000
- **Home display:** http://localhost:4000/dashboard/home
- **API endpoint:** http://localhost:4000/api/messages

---

## Twilio Local Development

Twilio needs a public URL to send webhooks to. Use ngrok to tunnel:

```bash
ngrok http 4000
```

Then configure the Twilio webhook URL in your Twilio console:
- Go to Phone Numbers → your number → Messaging Configuration
- Set "A message comes in" webhook to: `https://your-ngrok-url.ngrok.io/webhooks/twilio`
- Method: POST

Update your env:

```bash
export TWILIO_WEBHOOK_URL="https://your-ngrok-url.ngrok.io/webhooks/twilio"
```

---

## Google OAuth Local Setup

1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Create a new project (or use existing)
3. Enable the Google Calendar API and Gmail API
4. Create OAuth 2.0 credentials (Web application)
5. Add `http://localhost:4000/auth/google/callback` as an authorized redirect URI
6. Copy the client ID and client secret to your `.env`

Gmail scope needed: `https://www.googleapis.com/auth/gmail.readonly`
Calendar scope needed: `https://www.googleapis.com/auth/calendar`

---

## Database

Nora uses SQLite. The database file lives at `nora_dev.db` (dev) and `nora_test.db` (test) in the project root.

```bash
# Create database
mix ecto.create

# Run migrations
mix ecto.migrate

# Rollback last migration
mix ecto.rollback

# Reset (drop + create + migrate)
mix ecto.reset

# Reset with seed data
mix ecto.reset && mix run priv/repo/seeds.exs
```

The database file is gitignored. Each developer gets their own local database.

---

## Running Tests

```bash
# Run all tests
mix test

# Run a specific test file
mix test test/nora/calendar/agent_test.exs

# Run a specific test by line number
mix test test/nora/calendar/agent_test.exs:42

# Run only work-in-progress tests
mix test --only wip

# Run tests with coverage
mix test --cover

# Run tests in watch mode (requires mix_test_watch)
mix test.watch
```

### Test Environment

Tests use a separate database (`nora_test.db`) and sandbox connections via `Ecto.Adapters.SQL.Sandbox`. External services are mocked via Mox — tests never hit real APIs.

The test environment is configured in `config/test.exs`:

```elixir
config :nora, Nora.Repo,
  database: "nora_test.db",
  pool: Ecto.Adapters.SQL.Sandbox

config :nora, :llm_provider, Nora.LLM.MockProvider
config :nora, :sms_provider, Nora.Channels.MockSMS
config :nora, :transcription_provider, Nora.Channels.MockTranscription
```

---

## Code Quality

```bash
# Format code
mix format

# Check formatting (CI-friendly)
mix format --check-formatted

# Run Credo (strict mode)
mix credo --strict

# Run Dialyzer (if configured)
mix dialyzer
```

All three checks must pass before code is considered complete.

---

## E2E Tests (Playwright)

Playwright tests run against a live Phoenix server and exercise full user journeys through the browser.

### Setup

```bash
# Install Playwright and browsers (first time only)
npm init -y  # if no package.json exists
npm install -D @playwright/test
npx playwright install
```

### Running

```bash
# Run all E2E tests
npx playwright test

# Run tests for a specific area
npx playwright test qa/dashboard

# Run with visible browser (debugging)
npx playwright test --headed

# Interactive UI mode
npx playwright test --ui

# View the last test report
npx playwright show-report
```

### How it works

Playwright is configured (in `qa/playwright.config.ts`) to:
1. Start the Phoenix server with `MIX_ENV=e2e mix phx.server` on port 4002
2. Reset the database via `MIX_ENV=e2e mix ecto.reset`
3. Seed test data from `priv/repo/e2e_seeds.exs`
4. Run tests against `http://localhost:4002`

The `e2e` environment uses mock providers for LLM, SMS, and transcription — no real external API calls are made.

See `docs/CONVENTIONS.md` for full Playwright testing conventions.

---

## Useful IEx Commands

```elixir
# Check app config
Nora.Config.assistant_name()

# Look up a user by phone
Nora.Accounts.get_user_by_phone("+15551234567")

# Manually process a message through the Orchestrator
Nora.Orchestrator.Orchestrator.process_message(user_id, "Schedule a meeting tomorrow at 2pm", :console)

# Send a test SMS
Nora.Channels.SMS.send_message(user, "Hello from Nora!")

# Check pending approvals
Nora.Approval.Manager.pending_for_user(user_id)

# Query today's events
Nora.Calendar.Agent.query_events(user_id, Date.range(Date.utc_today(), Date.utc_today()))

# Trigger a morning briefing manually
Nora.Services.Briefing.send_briefing(user_id)
```

---

## Project Structure

```
nora/
├── config/
│   ├── config.exs          # Shared config
│   ├── dev.exs              # Dev environment
│   ├── test.exs             # Test environment
│   ├── prod.exs             # Production
│   └── runtime.exs          # Runtime config (env vars)
├── lib/
│   ├── nora/                # Business logic (see ARCHITECTURE.md for full tree)
│   └── nora_web/            # Phoenix web layer
├── priv/
│   ├── repo/
│   │   ├── migrations/      # Ecto migrations
│   │   └── seeds.exs        # Seed data
│   └── static/              # Static assets
├── test/
│   ├── nora/                # Business logic tests
│   ├── nora_web/            # Web layer tests
│   └── support/             # Test helpers, fixtures, mocks
├── assets/                  # Frontend assets (JS, CSS)
├── docs/
│   ├── DESIGN_SPEC.md       # Full design specification
│   ├── ARCHITECTURE.md      # Technical architecture
│   ├── CONVENTIONS.md       # Coding standards
│   └── SETUP.md             # This file
├── CLAUDE.md                # Claude Code context
├── TODO.md                  # Implementation plan
├── .env.example             # Environment variable template
├── .formatter.exs           # Elixir formatter config
├── .credo.exs               # Credo config
├── mix.exs                  # Project definition
└── mix.lock                 # Dependency lock
```

---

## Troubleshooting

### SQLite "database is locked"

This can happen if multiple processes access the database simultaneously. Ensure only one `mix phx.server` is running. For tests, make sure `Ecto.Adapters.SQL.Sandbox` is configured.

### Twilio webhooks not arriving

- Confirm ngrok is running and the tunnel URL matches what's configured in Twilio
- Check ngrok's web inspector at http://localhost:4040 for incoming requests
- Verify the webhook path is `/webhooks/twilio` (not `/webhook/twilio`)

### Google OAuth redirect mismatch

The redirect URI in your `.env` must exactly match what's configured in Google Cloud Console, including protocol and port: `http://localhost:4000/auth/google/callback`

### Oban jobs not running

Oban requires the database to be up. Check that `mix ecto.migrate` has been run. In dev, verify Oban is in the supervision tree in `application.ex`. Check the `oban_jobs` table for failed jobs:

```elixir
Nora.Repo.all(Oban.Job) |> Enum.filter(& &1.state == "retryable")
```

### Tests failing with "no process" errors

GenServer agents may not be started in the test environment. Either start them in your test setup or use Mox to mock the agent's public API.
