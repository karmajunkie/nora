# Conventions

> Elixir coding standards for Nora. All code contributed to this project must follow these conventions.
> Claude Code should treat these as hard rules, not suggestions.

---

## TDD Workflow

Tests are written **before** implementation. This is non-negotiable.

The workflow for every feature:

1. Write a failing test that describes the desired behavior
2. Run the test — confirm it fails for the right reason
3. Write the minimum code to make the test pass
4. Refactor while keeping tests green
5. Add documentation (`@moduledoc`, `@doc`, `@spec`)
6. Run `mix format`, `mix credo --strict`, `mix test`

Tag work-in-progress tests with `@tag :wip` so they can be run in isolation:

```elixir
@tag :wip
test "creates an event through the approval flow" do
  # ...
end
```

Run with: `mix test --only wip`

---

## Module Organization

### Domain-Grouped Naming

Every domain gets its own top-level namespace under `Nora`:

```
Nora.Calendar.Agent       # GenServer
Nora.Calendar.Schema      # Ecto schema
Nora.Calendar.Queries     # Query functions (no side effects)
Nora.Calendar.GoogleAPI    # External API client
Nora.Calendar.Sync         # Sync logic
Nora.Calendar.SyncWorker   # Oban worker
```

### Module File Layout

Every module follows this internal structure in order:

```elixir
defmodule Nora.Calendar.Agent do
  @moduledoc """
  One-paragraph description of what this module does and why it exists.
  """

  use GenServer
  # or: use Ecto.Schema, use Oban.Worker, etc.

  alias Nora.Calendar.Schema
  alias Nora.Approval.Manager

  require Logger

  # ── Types ───────────────────────────────────────────────────

  @type event_params :: %{
          title: String.t(),
          start_time: DateTime.t(),
          end_time: DateTime.t()
        }

  # ── Public API ──────────────────────────────────────────────

  @doc "Start the agent."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    # ...
  end

  # ── Callbacks ───────────────────────────────────────────────

  @impl true
  def init(opts) do
    # ...
  end

  # ── Private ─────────────────────────────────────────────────

  defp do_something do
    # ...
  end
end
```

Use comment dividers (`# ── Section ──`) to separate logical sections. Keep them consistent across all modules.

### Context Modules

For domains with complex query logic, use a context module (Phoenix convention):

```elixir
# Nora.Calendar context — pure query/persistence functions
defmodule Nora.Calendar do
  @moduledoc "Context for calendar event persistence and queries."

  alias Nora.Calendar.Schema
  alias Nora.Repo

  @doc "List events for a user in a date range."
  @spec list_events(integer(), Date.t(), Date.t()) :: [Schema.t()]
  def list_events(user_id, start_date, end_date) do
    Schema
    |> where([e], e.user_id == ^user_id)
    |> where([e], e.start_time >= ^start_date and e.start_time <= ^end_date)
    |> Repo.all()
  end
end

# Nora.Calendar.Agent — GenServer that uses the context
defmodule Nora.Calendar.Agent do
  # Delegates to Nora.Calendar for data access
end
```

---

## Documentation

### @moduledoc

Every module must have a `@moduledoc`. No exceptions.

```elixir
@moduledoc """
Manages the approval lifecycle for agent-proposed actions.

All domain agent mutations go through this module before execution.
Sends SMS proposals with numbered options, handles user responses,
supports delegation between household members, and expires stale
approvals after a configurable timeout (default: 8 hours).
"""
```

Keep it concise but informative. Answer: what does this module do, and why does it exist?

### @doc

Every public function must have a `@doc`.

```elixir
@doc """
Propose an action for user approval.

Creates an approval record, formats an SMS with numbered options,
and sends it to the user. Returns `{:ok, :approval_pending}` immediately.

The `callback_fn` is invoked if the user approves.
"""
@spec request_approval(String.t(), integer(), String.t(), map(), function()) ::
        {:ok, :approval_pending} | {:error, term()}
def request_approval(agent, user_id, action_type, payload, callback_fn) do
  # ...
end
```

### @spec

Every public function must have a `@spec`. Use custom types for complex signatures:

```elixir
@type intent_result :: {:ok, Nora.Orchestrator.Intent.t()} | {:error, term()}

@spec parse_intent(String.t(), keyword()) :: intent_result()
def parse_intent(text, opts \\ []) do
  # ...
end
```

### Private functions

Private functions do not require `@doc` or `@spec`, but add them if the function is complex or non-obvious.

---

## Error Handling

### Pattern Tuples for Expected Failures

Use `{:ok, result}` / `{:error, reason}` for operations that can fail in expected ways:

```elixir
case Nora.Calendar.GoogleAPI.create_event(params) do
  {:ok, event} -> handle_success(event)
  {:error, :token_expired} -> refresh_and_retry(params)
  {:error, reason} -> Logger.error("Failed to create event: #{inspect(reason)}")
end
```

### Raise for Programmer Errors

Raise when something should never happen if the code is correct:

```elixir
def get_user!(id) do
  Repo.get!(User, id)  # Raises if not found — this is a bug if it happens
end
```

### Bang Functions

Follow Elixir convention — provide both `get_user/1` (returns `{:ok, user}` / `{:error, :not_found}`) and `get_user!/1` (returns user or raises):

```elixir
@spec get_user(integer()) :: {:ok, User.t()} | {:error, :not_found}
def get_user(id) do
  case Repo.get(User, id) do
    nil -> {:error, :not_found}
    user -> {:ok, user}
  end
end

@spec get_user!(integer()) :: User.t()
def get_user!(id) do
  Repo.get!(User, id)
end
```

### Let It Crash (Agents)

GenServer agents should let truly unexpected errors crash. The supervisor will restart them. Don't defensively catch everything:

```elixir
# Good — let it crash if state is corrupted
@impl true
def handle_call({:query_events, user_id, range}, _from, state) do
  events = Nora.Calendar.list_events(user_id, range.first, range.last)
  {:reply, {:ok, events}, state}
end

# Bad — hiding errors
@impl true
def handle_call({:query_events, user_id, range}, _from, state) do
  try do
    events = Nora.Calendar.list_events(user_id, range.first, range.last)
    {:reply, {:ok, events}, state}
  rescue
    e -> {:reply, {:error, e}, state}  # Don't do this
  end
end
```

---

## Pipes

Always use the pipe operator when chaining 2 or more operations:

```elixir
# Good
user
|> Nora.Accounts.get_oauth_token(:google)
|> refresh_if_expired()

# Good — even for just 2 operations
params
|> Map.put(:user_id, user_id)
|> Nora.Calendar.create_event()

# Bad
Nora.Calendar.create_event(Map.put(params, :user_id, user_id))
```

Start pipe chains with a data value, not a function call:

```elixir
# Good
text
|> String.trim()
|> String.downcase()

# Avoid
String.trim(text)
|> String.downcase()
```

---

## Ecto Schemas

### Schema Conventions

```elixir
defmodule Nora.Calendar.Schema do
  @moduledoc "Ecto schema for cached calendar events."

  use Ecto.Schema
  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  schema "events" do
    belongs_to :user, User

    field :google_id, :string
    field :title, :string
    field :start_time, :utc_datetime
    field :end_time, :utc_datetime
    field :location, :string
    field :attendees, {:array, :string}, default: []
    field :recurrence, :string
    field :privacy_tier, Ecto.Enum, values: [:shared, :private, :strategic], default: :strategic

    timestamps()
  end

  @required_fields ~w(user_id title start_time end_time)a
  @optional_fields ~w(google_id location attendees recurrence privacy_tier)a

  @doc "Changeset for creating or updating an event."
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(event, attrs) do
    event
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> foreign_key_constraint(:user_id)
  end
end
```

Rules:
- Always define `@type t :: %__MODULE__{}` for every schema
- Always use `timestamps()` (inserted_at, updated_at)
- Group fields by: associations first, then required fields, then optional fields
- Use `Ecto.Enum` for fields with a fixed set of values
- Define `@required_fields` and `@optional_fields` module attributes
- Every schema has a `changeset/2` function

### Migrations

- Migration filenames should be descriptive: `create_events`, `add_privacy_tier_to_events`
- Always add indexes on foreign keys and frequently queried columns
- Include `timestamps()` in every table
- Use `references(:users, on_delete: :delete_all)` for user-owned data

---

## GenServer Conventions

### Public API Wraps GenServer Calls

Callers never use `GenServer.call/2` directly:

```elixir
# Good — public API function
def query_events(user_id, date_range) do
  GenServer.call(__MODULE__, {:query_events, user_id, date_range})
end

# Bad — caller uses GenServer directly
GenServer.call(Nora.Calendar.Agent, {:query_events, user_id, date_range})
```

### Naming

Agents are registered with their module name:

```elixir
def start_link(opts) do
  GenServer.start_link(__MODULE__, opts, name: __MODULE__)
end
```

### State

Keep GenServer state minimal. Use SQLite for persistence, ETS for caches, and GenServer state only for process-local configuration:

```elixir
@impl true
def init(opts) do
  state = %{
    sync_interval: Keyword.get(opts, :sync_interval, :timer.minutes(10)),
    last_synced_at: nil
  }
  {:ok, state}
end
```

---

## Testing

### Test Structure

Mirror the `lib/` directory structure in `test/`:

```
lib/nora/calendar/agent.ex → test/nora/calendar/agent_test.exs
lib/nora/calendar/schema.ex → test/nora/calendar/schema_test.exs
```

### Test Naming

Use descriptive test names that read as sentences:

```elixir
describe "query_events/2" do
  test "returns events within the date range for the given user" do
  end

  test "returns empty list when no events exist" do
  end

  test "does not return events belonging to other users" do
  end
end
```

### Fixtures and Factories

Use factory functions in `test/support/fixtures/`:

```elixir
defmodule Nora.Fixtures do
  alias Nora.Repo

  def user_fixture(attrs \\ %{}) do
    {:ok, user} =
      %Nora.Accounts.User{}
      |> Nora.Accounts.User.registration_changeset(
        Map.merge(
          %{
            email: "user_#{System.unique_integer()}@example.com",
            phone_number: "+1555#{:rand.uniform(9_999_999) |> Integer.to_string() |> String.pad_leading(7, "0")}",
            password: "valid_password_123"
          },
          attrs
        )
      )
      |> Repo.insert()

    user
  end

  def event_fixture(user, attrs \\ %{}) do
    {:ok, event} =
      %Nora.Calendar.Schema{}
      |> Nora.Calendar.Schema.changeset(
        Map.merge(
          %{
            user_id: user.id,
            title: "Test Event",
            start_time: DateTime.utc_now(),
            end_time: DateTime.utc_now() |> DateTime.add(3600)
          },
          attrs
        )
      )
      |> Repo.insert()

    event
  end
end
```

### Mocking External Services

Use Mox for all external service calls. Never hit real APIs in tests.

```elixir
# In a test:
import Mox

setup :verify_on_exit!

test "creates event in Google Calendar on approval" do
  Nora.LLM.MockProvider
  |> expect(:parse_intent, fn text, _opts ->
    {:ok, %Intent{domain: :calendar, action: :create, confidence: 0.95}}
  end)

  Nora.Channels.MockSMS
  |> expect(:send_message, fn _to, _body, _opts ->
    {:ok, %{sid: "SM123"}}
  end)

  # ... test logic
end
```

### Async Tests

Use `async: true` on test modules that don't share state:

```elixir
defmodule Nora.Calendar.SchemaTest do
  use Nora.DataCase, async: true
  # ...
end
```

Do NOT use `async: true` on tests that interact with GenServer agents or shared ETS tables.

---

## E2E / QA Tests (Playwright)

Nora uses a three-tier test pyramid:
- **Unit tests (ExUnit + Mox):** Individual modules, schemas, context functions
- **Integration tests (ConnTest + LiveViewTest):** Controllers, LiveView interactions, multi-module flows
- **E2E tests (Playwright):** Full browser-based user journeys against a running server

### When to Write Playwright Tests

Write Playwright tests **only for steps with user-facing UI.** These steps are marked with **Playwright** in `TODO.md`. Examples:
- Login/logout and registration flows
- Dashboard sections (Today, Approvals, Meals, Family, etc.)
- Setup wizard
- Home display (Raspberry Pi view)
- Grocery list checkbox interactions
- Preference editing

Do NOT write Playwright tests for:
- API endpoints (use `ConnTest`)
- GenServer logic (use `ExUnit`)
- Schema validations (use `DataCase`)
- Oban workers (use `ExUnit` with `Oban.Testing`)
- LLM parsing (use `ExUnit` with mocked providers)

### Directory Structure

```
qa/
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
│   ├── auth.ts          # Login helper (reusable across tests)
│   ├── seed.ts          # Database seeding via API or direct calls
│   └── server.ts        # Server lifecycle management
├── playwright.config.ts
└── global-setup.ts      # Start Phoenix server, seed DB
```

Organize tests by feature area, mirroring the dashboard sections.

### Test Naming

Use descriptive file names and test descriptions:

```typescript
// qa/dashboard/approvals.spec.ts
test.describe('Approval Queue', () => {
  test('displays pending approvals for the logged-in user', async ({ page }) => {
    // ...
  });

  test('approving an action removes it from the queue', async ({ page }) => {
    // ...
  });

  test('does not show other users private approvals', async ({ page }) => {
    // ...
  });
});
```

### Server & Configuration

Playwright tests run against a live Phoenix server. Use a dedicated `e2e` Mix environment:

```elixir
# config/e2e.exs
import Config

# Start the server for Playwright
config :nora, NoraWeb.Endpoint, server: true

# Use mock providers — no real external API calls
config :nora, :llm_provider, Nora.LLM.MockProvider
config :nora, :sms_provider, Nora.Channels.MockSMS
config :nora, :transcription_provider, Nora.Channels.MockTranscription

# Use a separate database
config :nora, Nora.Repo,
  database: "nora_e2e.db",
  pool: Ecto.Adapters.SQL.Sandbox
```

Start the server before tests in `global-setup.ts`:

```typescript
// qa/global-setup.ts
import { execSync } from 'child_process';

export default async function globalSetup() {
  execSync('MIX_ENV=e2e mix ecto.reset', { stdio: 'inherit' });
  // Server is started by playwright.config.ts webServer option
}
```

Configure `playwright.config.ts` to manage the server lifecycle:

```typescript
// qa/playwright.config.ts
import { defineConfig } from '@playwright/test';

export default defineConfig({
  testDir: '.',
  globalSetup: './global-setup.ts',
  use: {
    baseURL: 'http://localhost:4002',
  },
  webServer: {
    command: 'MIX_ENV=e2e mix phx.server',
    port: 4002,
    reuseExistingServer: !process.env.CI,
  },
});
```

### Authentication in E2E Tests

Create a reusable login helper rather than going through the login form in every test:

```typescript
// qa/helpers/auth.ts
import { Page } from '@playwright/test';

export async function loginAs(page: Page, email: string, password: string) {
  await page.goto('/users/log_in');
  await page.fill('[name="user[email]"]', email);
  await page.fill('[name="user[password]"]', password);
  await page.click('button[type="submit"]');
  await page.waitForURL('/dashboard');
}
```

For tests that need auth but aren't testing the login flow, save and reuse browser state:

```typescript
// qa/helpers/auth.ts
export async function loginAndSaveState(browser, email, password, statePath) {
  const context = await browser.newContext();
  const page = await context.newPage();
  await loginAs(page, email, password);
  await context.storageState({ path: statePath });
  await context.close();
}
```

### Data Seeding

Seed test data via a Mix task or a dedicated API endpoint (only available in `e2e` env):

```typescript
// qa/helpers/seed.ts
import { execSync } from 'child_process';

export function seedDatabase() {
  execSync('MIX_ENV=e2e mix run priv/repo/e2e_seeds.exs', { stdio: 'inherit' });
}
```

The seed script should create:
- Two household users with known credentials
- Sample calendar events, tasks, meals, family members
- Pending approvals for testing the approval queue
- Enough data to exercise all dashboard sections

### Privacy Assertions

E2E tests are especially valuable for verifying privacy enforcement — things that are hard to unit test because they span the full stack:

```typescript
test('User A cannot see User B private health data', async ({ browser }) => {
  // Login as User A
  const contextA = await browser.newContext({ storageState: 'qa/.auth/user-a.json' });
  const pageA = await contextA.newPage();
  await pageA.goto('/dashboard/health');

  // Verify User A sees only their own health records
  await expect(pageA.locator('[data-testid="health-record"]')).toHaveCount(2);

  // Login as User B
  const contextB = await browser.newContext({ storageState: 'qa/.auth/user-b.json' });
  const pageB = await contextB.newPage();
  await pageB.goto('/dashboard/health');

  // Verify User B sees different records
  await expect(pageB.locator('[data-testid="health-record"]')).toHaveCount(1);
});
```

### Running Playwright Tests

```bash
# Run all E2E tests
npx playwright test

# Run a specific test file
npx playwright test qa/dashboard/approvals.spec.ts

# Run with visible browser (debugging)
npx playwright test --headed

# Run with Playwright UI mode (interactive)
npx playwright test --ui

# Generate HTML report
npx playwright show-report
```

---

## Phoenix / LiveView

### Controllers

- Thin controllers — delegate to context modules
- Pattern match on expected params in function heads
- Return meaningful HTTP status codes

### LiveView

- Keep `mount/3` minimal — load only what's needed for the initial render
- Use `handle_event/3` for user interactions
- Use `handle_info/2` for PubSub messages
- Subscribe to PubSub topics in `mount/3`
- Use assigns sparingly — compute derived data in the template or components

### Components

- Shared UI components go in `lib/nora_web/live/components/`
- Use function components (not live components) unless the component needs its own lifecycle
- Pass data in, emit events out — no direct PubSub in components

---

## Logging

Use `Logger` with appropriate levels:

```elixir
require Logger

Logger.debug("Processing message for user #{user_id}")
Logger.info("Morning briefing sent to #{user.email}")
Logger.warning("OAuth token expired for user #{user_id}, refreshing")
Logger.error("Failed to create Google Calendar event: #{inspect(reason)}")
```

Rules:
- `debug` — Detailed flow information, useful during development
- `info` — Significant events (briefing sent, approval completed, sync finished)
- `warning` — Recoverable issues (token expired, API rate limited, retrying)
- `error` — Failures that need attention (API call failed, agent crashed)

Never log sensitive data (tokens, passwords, email content, health records).

---

## Configuration

All configurable values go through `Nora.Config`:

```elixir
defmodule Nora.Config do
  @moduledoc "Centralized configuration access."

  @doc "The assistant's display name."
  @spec assistant_name() :: String.t()
  def assistant_name, do: Application.get_env(:nora, :assistant_name, "Nora")

  @doc "The configured LLM provider module."
  @spec llm_provider() :: module()
  def llm_provider, do: Application.get_env(:nora, :llm_provider)

  @doc "Approval timeout in seconds."
  @spec approval_timeout() :: integer()
  def approval_timeout, do: Application.get_env(:nora, :approval_timeout, 28_800)  # 8 hours

  @doc "Email polling interval in minutes."
  @spec email_poll_interval() :: integer()
  def email_poll_interval, do: Application.get_env(:nora, :email_poll_interval, 5)
end
```

Never use `Application.get_env` directly in business logic — always go through `Nora.Config`.

---

## Git Conventions

### Commit Messages

Use conventional commits with the TODO step number prefix when completing a TODO item:

```
[2.1] feat(privacy): add Privacy Engine with three-tier model
[2.5] feat(calendar): add conflict detection across household members
[2.2] fix(approval): handle delegation when partner has no phone number
```

For non-TODO work (bug fixes, refactors, docs updates), omit the prefix:

```
fix(approval): handle delegation when partner has no phone number
test(email): add triage classification tests
docs(architecture): update supervision tree diagram
refactor(orchestrator): extract intent routing to separate module
chore(deps): update oban to 2.18
```

### Branch Naming

```
feature/layer-1-orchestrator
feature/calendar-agent
fix/approval-timeout-bug
```
