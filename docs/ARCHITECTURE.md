# Architecture

> Technical architecture reference for Nora. This document focuses on code-level details:
> module responsibilities, supervision tree, message passing patterns, behaviour definitions,
> and data flow. For feature-level design, see `docs/DESIGN_SPEC.md`.

---

## Supervision Tree

```
Nora.Application (Application)
├── Nora.Repo (Ecto.Repo — SQLite)
├── NoraWeb.Endpoint (Phoenix.Endpoint)
├── NoraWeb.Telemetry (Telemetry supervisor)
├── {Oban, oban_config()} (Background job processing)
├── Nora.Orchestrator.Orchestrator (GenServer)
├── Nora.Privacy.Engine (GenServer)
├── Nora.Approval.Manager (GenServer)
├── Nora.Calendar.Agent (GenServer)
├── Nora.Tasks.Agent (GenServer)
├── Nora.Email.Agent (GenServer)
├── Nora.Meals.Agent (GenServer)
├── Nora.Family.Agent (GenServer)
├── Nora.Health.Agent (GenServer)
├── Nora.Finance.Agent (GenServer)
├── Nora.Social.Agent (GenServer)
├── Nora.Routines.Agent (GenServer)
├── Nora.Services.Weather (GenServer)
└── Nora.Intelligence.LearningEngine (GenServer)
```

All agents are started by `Nora.Application.start/2` as children of the main supervisor with `:one_for_one` strategy. An agent crash does not affect other agents.

Agents are added incrementally by build layer. Layer 1 starts with only the Orchestrator. Each layer adds its agents to the supervision tree.

---

## Data Flow

### Inbound Message (SMS)

```
Twilio HTTP POST
  → NoraWeb.Webhooks.TwilioController.create/2
    → Validate Twilio signature
    → Nora.Accounts.get_user_by_phone/1
    → Nora.Orchestrator.Orchestrator.process_message/3
      → Check if this is an approval response (ApprovalManager)
      → If not, parse intent via Nora.LLM.parse_intent/1
      → Nora.Privacy.Engine.check_access/3
      → Route to domain agent
      → Agent returns proposed action
      → Nora.Approval.Manager.request_approval/4
        → Nora.Channels.SMS.send_message/2 (approval SMS)
    → Store conversation in DB
    → Return TwiML response
```

### Inbound Message (iPhone Shortcut API)

```
HTTP POST /api/messages
  → NoraWeb.API.MessageController.create/2
    → Authenticate via bearer token
    → If audio: Nora.Channels.Transcription.transcribe/1
    → Nora.Orchestrator.Orchestrator.process_message/3
      → (same flow as SMS)
    → Return JSON response
```

### Inbound Message (LiveView Dashboard)

```
User types in dashboard
  → NoraWeb.DashboardLive.handle_event("send_message", ...)
    → Nora.Orchestrator.Orchestrator.process_message/3
      → (same flow as SMS)
    → Push response to socket via LiveView assigns
```

### Approval Response

```
User replies "1" via SMS
  → TwilioController receives message
  → Orchestrator detects pending approval for this user
  → Nora.Approval.Manager.handle_response/2
    → Update approval record (pending → approved)
    → Execute callback on originating agent
    → Agent performs external action (Google Calendar, Todoist, etc.)
    → Send confirmation SMS to user
    → Broadcast update via PubSub (dashboard refreshes)
```

### Morning Briefing (Scheduled)

```
Oban cron triggers Nora.Services.Briefing worker
  → For each user where briefing_time matches now:
    → Query Nora.Calendar.Agent.query_events/2
    → Query Nora.Tasks.Agent.due_today/1
    → Query Nora.Email.Agent.tier2_highlights/1
    → Query Nora.Meals.Agent.tonight/0
    → Query Nora.Family.Agent.today_logistics/0
    → Query Nora.Services.Weather.get_today/0
    → Query Nora.Calendar.Agent.detect_conflicts/2
    → Compose briefing via LLM
    → Nora.Channels.SMS.send_message/2
```

### Email Polling (Scheduled)

```
Oban recurring job triggers Nora.Email.Agent polling
  → For each user with Gmail OAuth:
    → Fetch new emails since last poll via Gmail API
    → For each email:
      → Check VIP sender cache
      → If unknown sender: classify via LLM (fast/cheap model)
      → Store classification in sender cache
      → Assign tier (1/2/3/ignored)
      → If Tier 1: send immediate SMS alert
      → If actionable: extract action items via LLM, propose tasks
      → Store in emails table
    → Update reply tracking (detect awaiting-reply threads)
    → Nudge if threshold exceeded (default: 3 days)
```

---

## Behaviours

### Nora.LLM.Provider

```elixir
defmodule Nora.LLM.Provider do
  @moduledoc "Behaviour for LLM provider implementations."

  @type message :: %{role: String.t(), content: String.t()}
  @type intent :: Nora.Orchestrator.Intent.t()

  @callback chat(messages :: [message()], opts :: keyword()) ::
              {:ok, String.t()} | {:error, term()}

  @callback parse_intent(text :: String.t(), opts :: keyword()) ::
              {:ok, intent()} | {:error, term()}
end
```

Implementations: `Nora.LLM.Anthropic`, `Nora.LLM.OpenAI`, `Nora.LLM.Ollama`, `Nora.LLM.Mock`

Configured via:
```elixir
config :nora, :llm_provider, Nora.LLM.Anthropic
config :nora, :llm_model, "claude-sonnet-4-20250514"
config :nora, :llm_triage_provider, Nora.LLM.Anthropic  # Fast model for email triage
config :nora, :llm_triage_model, "claude-haiku-4-5-20251001"
```

### Nora.Channels.TranscriptionProvider

```elixir
defmodule Nora.Channels.TranscriptionProvider do
  @moduledoc "Behaviour for speech-to-text provider implementations."

  @callback transcribe(audio :: binary(), opts :: keyword()) ::
              {:ok, String.t()} | {:error, term()}
end
```

Implementations: `Nora.Channels.Transcription.OpenAI`, `Nora.Channels.Transcription.Local` (future)

### Nora.Channels.SMSProvider

```elixir
defmodule Nora.Channels.SMSProvider do
  @moduledoc "Behaviour for SMS provider implementations."

  @callback send_message(to :: String.t(), body :: String.t(), opts :: keyword()) ::
              {:ok, map()} | {:error, term()}

  @callback validate_signature(params :: map(), signature :: String.t(), url :: String.t()) ::
              :ok | {:error, :invalid_signature}
end
```

Implementation: `Nora.Channels.SMS.Twilio`

---

## Key Data Structures

### Intent

```elixir
defmodule Nora.Orchestrator.Intent do
  @moduledoc "Parsed intent from user input."

  @type t :: %__MODULE__{
          domain: domain(),
          action: action(),
          entities: map(),
          confidence: float(),
          target_user: :self | :partner | :shared,
          context_needed: boolean(),
          raw_text: String.t()
        }

  @type domain ::
          :calendar | :task | :email | :meal | :family | :health
          | :finance | :social | :routine | :general

  @type action :: :create | :update | :delete | :query | :suggest | :delegate

  defstruct [
    :domain,
    :action,
    :raw_text,
    entities: %{},
    confidence: 0.0,
    target_user: :self,
    context_needed: false
  ]
end
```

### Response

```elixir
defmodule Nora.Orchestrator.Response do
  @moduledoc "Response from the Orchestrator back to the input channel."

  @type t :: %__MODULE__{
          text: String.t(),
          intent: Nora.Orchestrator.Intent.t() | nil,
          approval_pending: boolean(),
          suggested_actions: [String.t()]
        }

  defstruct [
    :text,
    :intent,
    approval_pending: false,
    suggested_actions: []
  ]
end
```

### Approval

```elixir
defmodule Nora.Approval.Schema do
  use Ecto.Schema

  schema "approvals" do
    belongs_to :user, Nora.Accounts.User
    belongs_to :delegated_to, Nora.Accounts.User

    field :agent, :string          # e.g., "calendar", "task"
    field :action_type, :string    # e.g., "create_event", "delegate_task"
    field :payload, :map           # JSON — the proposed action details
    field :status, Ecto.Enum,
      values: [:pending, :approved, :modified, :rejected, :delegated, :expired]
    field :sms_options, :map       # The numbered options sent to the user
    field :expires_at, :utc_datetime
    field :responded_at, :utc_datetime

    timestamps()
  end
end
```

---

## Agent Pattern

All domain agents follow a consistent pattern. Here's the canonical structure:

```elixir
defmodule Nora.Calendar.Agent do
  @moduledoc """
  Calendar domain agent. Manages scheduling via Google Calendar.

  Maintains a local SQLite cache for fast conflict detection.
  All mutations go through the Approval Manager before execution.
  """

  use GenServer

  # ── Public API ──────────────────────────────────────────────

  @doc "Start the Calendar Agent."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc "Query events for a user within a date range."
  @spec query_events(user_id :: integer(), Date.Range.t()) :: {:ok, [map()]} | {:error, term()}
  def query_events(user_id, date_range) do
    GenServer.call(__MODULE__, {:query_events, user_id, date_range})
  end

  @doc "Propose creating a new calendar event. Goes through approval."
  @spec create_event(user_id :: integer(), params :: map()) :: {:ok, :approval_pending} | {:error, term()}
  def create_event(user_id, params) do
    GenServer.call(__MODULE__, {:create_event, user_id, params})
  end

  @doc "Detect scheduling conflicts across all household members."
  @spec detect_conflicts(user_id :: integer(), DateTime.t(), DateTime.t()) :: {:ok, [map()]}
  def detect_conflicts(user_id, start_time, end_time) do
    GenServer.call(__MODULE__, {:detect_conflicts, user_id, start_time, end_time})
  end

  # ── Callbacks ───────────────────────────────────────────────

  @impl true
  def init(_opts) do
    {:ok, %{}}
  end

  @impl true
  def handle_call({:query_events, user_id, date_range}, _from, state) do
    # Query local SQLite cache
    result = Nora.Calendar.Queries.events_in_range(user_id, date_range)
    {:reply, {:ok, result}, state}
  end

  @impl true
  def handle_call({:create_event, user_id, params}, _from, state) do
    # Don't execute — propose through approval
    Nora.Approval.Manager.request_approval(
      "calendar",
      user_id,
      "create_event",
      params,
      &execute_create_event/1
    )
    {:reply, {:ok, :approval_pending}, state}
  end

  # ── Private ─────────────────────────────────────────────────

  defp execute_create_event(payload) do
    # Called by ApprovalManager after user approves
    # Actually create the event in Google Calendar
    Nora.Calendar.GoogleAPI.create_event(payload)
  end
end
```

Key rules:
- Public API functions are the only way callers interact with the agent
- All mutation actions go through `Nora.Approval.Manager` — agents never execute directly
- Query actions (read-only) can return immediately
- Each agent has its own schemas, query modules, and API integration modules within its namespace
- Agents broadcast state changes via `Phoenix.PubSub` so LiveView dashboards update in real-time

---

## Privacy Engine Integration

Every response that crosses user boundaries passes through the Privacy Engine:

```elixir
# In the Orchestrator, before returning data to a user:
case Nora.Privacy.Engine.check_access(requesting_user_id, data_item, data_owner_id) do
  :allowed ->
    # Return data as-is
    data_item

  :redacted ->
    # Return strategically surfaced version
    Nora.Privacy.Engine.redact(data_item)

  :denied ->
    # Don't include this data at all
    nil
end
```

Privacy tiers are assigned at the schema level:
```elixir
# In any schema:
field :privacy_tier, Ecto.Enum, values: [:shared, :private, :strategic], default: :private
```

Default rules (overridable per user):
- Calendar events: `:strategic` (title redacted to "busy" for non-owner)
- Email content: `:private`
- Tasks (Todoist): `:private`
- Tasks (Asana/work): `:private`
- Bills: `:shared`
- Meal plans: `:shared`
- Grocery lists: `:shared`
- Family schedules: `:shared`
- Health records: `:private` (strategic on shared calendar as "appointment")
- Habits: `:private`
- Contacts/birthdays: `:shared`

---

## Approval Manager Callbacks

When an agent requests approval, it provides a callback function that executes on approval:

```elixir
Nora.Approval.Manager.request_approval(
  agent_name,     # "calendar" — identifies the originating agent
  user_id,        # Who to ask for approval
  action_type,    # "create_event" — what kind of action
  payload,        # %{title: "...", start: ..., end: ...} — action details
  callback_fn     # fn(payload) -> {:ok, result} | {:error, reason}
)
```

The ApprovalManager:
1. Creates an approval record (status: `:pending`, expires_at: now + 8 hours)
2. Formats an SMS with numbered options
3. Sends via `Nora.Channels.SMS`
4. When the user replies, matches the reply to the pending approval
5. On "1" (approve): calls `callback_fn.(payload)`
6. On "2" (modify): asks for modifications, updates payload, re-sends
7. On "3" (cancel): sets status to `:rejected`
8. On "4" (delegate): re-sends approval to the other household member
9. On timeout (8 hours): Oban job sets status to `:expired`

---

## PubSub Topics

Agents broadcast changes so LiveView dashboards update in real-time:

```elixir
# Publishing (from any agent):
Phoenix.PubSub.broadcast(Nora.PubSub, "calendar:#{user_id}", {:events_updated, events})
Phoenix.PubSub.broadcast(Nora.PubSub, "household:shared", {:meals_updated, meal_plan})
Phoenix.PubSub.broadcast(Nora.PubSub, "approvals:#{user_id}", {:new_approval, approval})

# Subscribing (in LiveView):
Phoenix.PubSub.subscribe(Nora.PubSub, "calendar:#{@current_user.id}")
Phoenix.PubSub.subscribe(Nora.PubSub, "household:shared")
Phoenix.PubSub.subscribe(Nora.PubSub, "approvals:#{@current_user.id}")
```

Topic naming convention:
- `"domain:#{user_id}"` — per-user updates (calendar, tasks, email, health, habits)
- `"household:shared"` — shared data updates (meals, groceries, bills, family, contacts)
- `"approvals:#{user_id}"` — approval notifications per user
- `"briefing:#{user_id}"` — briefing-related updates
- `"home_display"` — updates for the family home display (shared data only)

---

## Oban Job Schedule

```elixir
# In config/config.exs:
config :nora, Oban,
  repo: Nora.Repo,
  plugins: [
    {Oban.Plugins.Pruner, max_age: 60 * 60 * 24 * 7},  # Keep jobs 7 days
    {Oban.Plugins.Cron,
     crontab: [
       # Morning briefings — checked every minute, sends when user's briefing_time matches
       {"* * * * *", Nora.Services.Briefing, queue: :briefings},

       # Email polling — every 5 minutes
       {"*/5 * * * *", Nora.Email.PollWorker, queue: :email},

       # Weather refresh — every 6 hours
       {"0 */6 * * *", Nora.Services.WeatherWorker, queue: :services},

       # Approval expiration check — every 15 minutes
       {"*/15 * * * *", Nora.Approval.ExpirationWorker, queue: :approvals},

       # LifeAdmin nudge evaluation — every hour
       {"0 * * * *", Nora.LifeAdmin.NudgeWorker, queue: :nudges},

       # Learning engine pattern analysis — daily at 3 AM
       {"0 3 * * *", Nora.Intelligence.PatternWorker, queue: :intelligence},

       # Google Calendar sync — every 10 minutes
       {"*/10 * * * *", Nora.Calendar.SyncWorker, queue: :sync},

       # Todoist/Asana sync — every 10 minutes
       {"*/10 * * * *", Nora.Tasks.SyncWorker, queue: :sync},
     ]}
  ],
  queues: [
    default: 10,
    briefings: 2,
    email: 3,
    services: 2,
    approvals: 2,
    nudges: 2,
    intelligence: 1,
    sync: 3
  ]
```

---

## ETS Tables

```elixir
# Conversation context — maintained by Orchestrator
:ets.new(:nora_conversation_context, [:named_table, :set, :public])
# Key: user_id, Value: %{messages: [...], last_intent: %Intent{}, updated_at: DateTime}

# Email sender classification cache — maintained by Email Agent
:ets.new(:nora_sender_cache, [:named_table, :set, :public])
# Key: email_address, Value: %{tier: 1|2|3|:ignored, classified_at: DateTime}
```

---

## External API Integration Pattern

All external API calls follow a consistent pattern using `Req`:

```elixir
defmodule Nora.Calendar.GoogleAPI do
  @moduledoc "Google Calendar REST API client."

  @doc "Create a calendar event."
  @spec create_event(map()) :: {:ok, map()} | {:error, term()}
  def create_event(params) do
    user = Nora.Accounts.get_user!(params.user_id)
    token = Nora.Accounts.get_oauth_token(user, :google)

    Req.post(
      "https://www.googleapis.com/calendar/v3/calendars/primary/events",
      headers: [{"Authorization", "Bearer #{token.access_token}"}],
      json: format_event(params)
    )
    |> handle_response()
  end

  defp handle_response({:ok, %Req.Response{status: status, body: body}})
       when status in 200..299 do
    {:ok, body}
  end

  defp handle_response({:ok, %Req.Response{status: 401}}) do
    # Token expired — trigger refresh
    {:error, :token_expired}
  end

  defp handle_response({:ok, %Req.Response{status: status, body: body}}) do
    {:error, {status, body}}
  end

  defp handle_response({:error, reason}) do
    {:error, reason}
  end
end
```

Key rules:
- Every external API module lives in its domain namespace (e.g., `Nora.Calendar.GoogleAPI`, `Nora.Tasks.TodoistAPI`)
- All API calls return `{:ok, result}` or `{:error, reason}`
- OAuth token refresh is handled transparently
- Use Mox to mock these modules in tests — never hit real APIs in tests

---

## Testing Architecture

Nora uses a three-tier test pyramid:

1. **Unit tests (ExUnit + Mox):** Individual modules, schemas, context functions, GenServer logic
2. **Integration tests (ConnTest + LiveViewTest):** Controllers, LiveView interactions, multi-module flows
3. **E2E tests (Playwright):** Full browser-based user journeys against a running Phoenix server

### Test Directory Structure

```
test/                              # ExUnit — unit & integration tests
├── nora/
│   ├── orchestrator/
│   │   ├── orchestrator_test.exs
│   │   └── intent_test.exs
│   ├── calendar/
│   │   ├── agent_test.exs
│   │   └── schema_test.exs
│   ├── llm/
│   │   └── provider_test.exs
│   ├── approval/
│   │   └── manager_test.exs
│   ├── privacy/
│   │   └── engine_test.exs
│   └── ...
├── nora_web/
│   ├── controllers/
│   │   ├── api/
│   │   │   └── message_controller_test.exs
│   │   └── webhooks/
│   │       └── twilio_controller_test.exs
│   └── live/
│       ├── dashboard_live_test.exs
│       └── home_dashboard_live_test.exs
├── support/
│   ├── fixtures/           # Factory functions for test data
│   ├── mocks.ex            # Mox mock definitions
│   └── conn_case.ex        # Test helpers
└── test_helper.exs

qa/                                # Playwright — E2E / QA tests
├── auth/
│   ├── login.spec.ts
│   └── registration.spec.ts
├── dashboard/
│   ├── today.spec.ts
│   ├── approvals.spec.ts
│   ├── meals.spec.ts
│   ├── family.spec.ts
│   ├── history.spec.ts
│   └── preferences.spec.ts
├── home-display/
│   └── home-display.spec.ts
├── setup-wizard/
│   └── setup-wizard.spec.ts
├── helpers/
│   ├── auth.ts             # Login helper
│   ├── seed.ts             # Database seeding
│   └── server.ts           # Server lifecycle
├── playwright.config.ts
└── global-setup.ts
```

### Test Environments

```elixir
# config/test.exs — ExUnit tests (no server, sandbox DB)
config :nora, Nora.Repo,
  database: "nora_test.db",
  pool: Ecto.Adapters.SQL.Sandbox

# config/e2e.exs — Playwright tests (server running, mock providers)
config :nora, NoraWeb.Endpoint, server: true
config :nora, Nora.Repo, database: "nora_e2e.db"
```

Both environments use mock providers for external services:

```elixir
# Shared across test and e2e:
config :nora, :llm_provider, Nora.LLM.MockProvider
config :nora, :sms_provider, Nora.Channels.MockSMS
config :nora, :transcription_provider, Nora.Channels.MockTranscription
```

### Mock Definitions

```elixir
# In test/support/mocks.ex
Mox.defmock(Nora.LLM.MockProvider, for: Nora.LLM.Provider)
Mox.defmock(Nora.Channels.MockSMS, for: Nora.Channels.SMSProvider)
Mox.defmock(Nora.Channels.MockTranscription, for: Nora.Channels.TranscriptionProvider)
```

### What to Test Where

| Layer | Tool | Examples |
|-------|------|----------|
| **Unit** | ExUnit + Mox | Schema validations, context functions, intent parsing, privacy rules, agent logic |
| **Integration** | ConnTest / LiveViewTest | API endpoints, webhook handling, LiveView events, PubSub updates |
| **E2E** | Playwright | Login flow, dashboard interactions, approval queue, grocery checkboxes, privacy enforcement across users, setup wizard, home display |
