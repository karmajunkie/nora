# Nora — Implementation TODO

> A step-by-step implementation plan for building Nora, a semi-autonomous family assistant built with Elixir/Phoenix.
> Each step includes context, requirements, and testing criteria.
> Organized by build layer (see Design Spec v2.0, Section 13).

---

## Layer 1: Foundation

The minimum viable assistant. Text in, smart response out, with multi-user auth and SMS.

---

### 1.1 Project Scaffolding

**Context:** Generate a new Phoenix project with SQLite, configure the basic project structure, and set up the development environment. This is the skeleton everything else hangs on.

**Requirements:**
- [x] Generate Phoenix project: `mix phx.new nora --database sqlite3`
- [x] Configure `ecto_sqlite3` adapter in `config/dev.exs` and `config/test.exs`
- [x] Add core dependencies to `mix.exs`: `oban`, `req`, `mox` (add but don't configure Oban yet)
- [x] Set up configurable assistant name: `config :nora, :assistant_name, "Nora"`
- [x] Set up configurable personality: `config :nora, :personality, %{tone: :warm, humor: :light, verbosity: :concise, emoji_usage: :moderate, system_prompt: "You are Nora, a warm and efficient..."}`
- [x] Create a `Nora.Config` module that reads app config and provides helpers like `Config.assistant_name()`, `Config.personality()`
- [x] Set up `.formatter.exs`, `.credo.exs`, and basic CI config
- [x] Create initial README.md with project overview and setup instructions
- [x] Set up directory structure per domain-grouped naming: `lib/nora/orchestrator/`, `lib/nora/llm/`, `lib/nora/channels/`, `lib/nora/accounts/`, `lib/nora/approval/`, `lib/nora/privacy/`

**Testing:**
- [x] `mix test` passes with zero tests (clean scaffold)
- [x] `mix ecto.create` and `mix ecto.migrate` succeed
- [x] Application starts cleanly with `mix phx.server`
- [x] `Nora.Config.assistant_name()` returns `"Nora"`
- [x] `Nora.Config.personality()` returns the configured personality map

---

### 1.2 Multi-User Authentication

**Context:** Nora is a multi-user system with equal-access household members. Each user needs their own account with independent OAuth tokens, preferences, and phone number mapping. Use `mix phx.gen.auth` as the foundation.

**Requirements:**
- [x] Run `mix phx.gen.auth Accounts User users` for auth scaffolding
- [x] Extend the `users` schema with: `phone_number`, `role` (default: `"member"`), `briefing_time` (default: `"06:30"`), `timezone`
- [x] Create `Nora.Accounts` context functions: `get_user_by_phone/1`, `list_household_users/0`
- [x] Add phone number uniqueness constraint
- [x] Build a simple registration flow (limited to household members, not public signup)
- [x] Add session-based auth for the LiveView dashboard

**Testing:**
- [x] Can create a user with phone number, email, and password
- [x] `get_user_by_phone/1` returns the correct user
- [x] Phone number uniqueness is enforced at the DB level
- [x] Login/logout works via the web interface
- [x] Two separate users can be created and authenticated independently

**Playwright:**
- [x] Registration flow creates a new user and lands on dashboard
- [x] Login with valid credentials reaches dashboard
- [x] Login with invalid credentials shows error
- [x] Logout returns to login page
- [x] Unauthenticated visit to `/dashboard` redirects to login

---

### 1.3 Ecto Schemas & Migrations

**Context:** Create the core database tables that all agents will use. Keep it lean for Layer 1 — just conversations, approvals, and preferences. Domain-specific tables come in later layers.

**Requirements:**
- [x] `conversations` table: `user_id`, `channel` (sms/voice/web), `direction` (inbound/outbound), `content`, `intent` (jsonb), `timestamp`
- [x] `approvals` table: `user_id`, `agent`, `action_type`, `payload` (jsonb), `status` (pending/approved/modified/rejected/delegated/expired), `delegated_to` (user_id, nullable), `responded_at`, `expires_at`
- [x] `preferences` table: `user_id`, `category`, `key`, `value`, `confidence` (float), `updated_at`
- [x] Write Ecto schemas with proper associations, changesets, and validations
- [x] Add indexes on frequently queried columns (user_id, status, channel)

**Testing:**
- [x] All migrations run cleanly forward and backward (`mix ecto.migrate` / `mix ecto.rollback`)
- [x] Schemas validate required fields
- [x] Associations work (e.g., `user.conversations` preload)
- [x] Changesets reject invalid data (bad status values, missing required fields)

---

### 1.4 LLM Provider Behaviour, Intent Struct & Mock

**Context:** Define the provider-agnostic LLM interface. This step focuses on the contracts, data structures, and test mock — not the real API implementations. The mock is what the Orchestrator and all tests will use.

**Requirements:**
- [x] Define `Nora.LLM.Provider` behaviour with callbacks: `chat/2`, `parse_intent/2`
- [x] Define `Nora.Orchestrator.Intent` struct: `domain`, `action`, `entities` (map), `confidence` (float), `target_user`, `context_needed` (boolean), `raw_text`
- [x] Define `Nora.Orchestrator.Response` struct: `text`, `intent`, `approval_pending`, `suggested_actions`
- [x] Create `Nora.LLM` facade module that reads `config :nora, :llm_provider` and delegates
- [x] Create `Nora.LLM.Mock` provider for testing — returns configurable intent responses
- [x] Set up Mox mock: `Nora.LLM.MockProvider` for `Nora.LLM.Provider` behaviour
- [x] Configure test environment to use the mock provider
- [x] Support multi-tier model selection in config: `llm_provider` + `llm_model` for standard, `llm_triage_provider` + `llm_triage_model` for fast/cheap

**Testing:**
- [x] `Nora.LLM.parse_intent/2` delegates to the configured provider
- [x] `Nora.LLM.chat/2` delegates to the configured provider
- [x] Mock provider returns configurable responses
- [x] Provider can be swapped via config without code changes
- [x] Intent struct has correct fields and defaults
- [x] Response struct has correct fields and defaults

---

### 1.5 LLM Anthropic & OpenAI Implementations

**Context:** Build the real LLM provider implementations. These call external APIs via `Req` and parse responses into the Intent struct. The system prompt for intent parsing should return structured JSON.

**Requirements:**
- [x] Implement `Nora.LLM.Anthropic` module using `Req` to call Claude API
- [x] Implement `Nora.LLM.OpenAI` module as an alternative
- [x] Design the intent parsing system prompt — it should return structured JSON with domain, action, entities, and confidence
- [x] Handle API errors gracefully with retries and fallback responses
- [x] Parse LLM JSON responses into `%Nora.Orchestrator.Intent{}` structs
- [x] Use `Nora.Config.personality()` system prompt for `chat/2` calls

**Testing:**
- [x] `Nora.LLM.Anthropic.parse_intent/2` returns `{:ok, %Intent{}}` (mock the HTTP call via Mox/Req test adapter)
- [x] `Nora.LLM.OpenAI.parse_intent/2` returns `{:ok, %Intent{}}` (mock the HTTP call)
- [x] Unknown intents return low confidence and `context_needed: true`
- [x] API errors return `{:error, reason}` without crashing
- [x] Malformed LLM JSON responses are handled gracefully

---

### 1.6 Orchestrator GenServer

**Context:** The Orchestrator is the brain — it receives all inbound messages, identifies the user, parses intent via the LLM, and routes to the appropriate agent. For Layer 1, it just parses intent and responds conversationally (no agent execution yet).

**Requirements:**
- [x] Implement `Nora.Orchestrator.Orchestrator` as a GenServer started by the application supervisor
- [x] `handle_call({:process_message, user_id, text, channel}, ...)` — main entry point
- [x] Identify the user from `user_id`, load context
- [x] Call `Nora.LLM.parse_intent/2` with the text
- [x] Maintain conversation context in ETS (last N messages per user for multi-turn)
- [x] Return a `%Response{text: "...", intent: %Intent{}, suggested_actions: []}`
- [x] Handle low-confidence intents by asking clarifying questions
- [x] Handle errors gracefully — never crash, always return a friendly response
- [x] Personality injection: prepend system prompt with configurable personality from `Nora.Config.personality()`
- [x] Use configurable assistant name in all responses

**Testing:**
- [x] Orchestrator starts as part of the supervision tree
- [x] Processing a simple message returns a response with parsed intent
- [x] Context is maintained across multiple messages from the same user
- [x] Low-confidence intents trigger clarification responses
- [x] Errors in LLM calls result in friendly fallback messages
- [x] Different users have independent conversation contexts

---

### 1.7 Phoenix API Endpoint (iPhone Shortcut)

**Context:** The iPhone action button shortcut sends text (Layer 1) or audio (Layer 5) to this endpoint. For now, accept text input, process it through the Orchestrator, and return a response.

**Requirements:**
- [x] Create `NoraWeb.API.MessageController` with `create/2` action
- [x] Accept JSON body: `{"text": "...", "user_token": "..."}`
- [x] Authenticate the user via a bearer token (simple API token per user, stored in the users table)
- [x] Pass the message to the Orchestrator
- [x] Return JSON response: `{"response": "...", "intent": {...}}`
- [x] Store the conversation (inbound + outbound) in the `conversations` table
- [x] Add rate limiting (basic, per-user)
- [x] Document the API endpoint for Shortcut configuration

**Testing:**
- [x] POST to `/api/messages` with valid token returns 200 with response
- [x] Invalid token returns 401
- [x] Missing text field returns 422
- [x] Response includes the assistant's conversational reply
- [x] Conversations are persisted with correct channel (`:api`), direction, and user_id
- [x] Rate limiting kicks in after threshold

---

### 1.8 Twilio SMS Integration

**Context:** Twilio is the primary conversational channel for both users. Nora has one Twilio number; she identifies users by their phone number. This handles both inbound (user texts Nora) and outbound (Nora texts user).

**Requirements:**
- [x] Define `Nora.Channels.SMSProvider` behaviour with callbacks: `send_message/3`, `validate_signature/3`
- [x] Implement `Nora.Channels.SMS.Twilio` using `Req` with the Twilio REST API
- [x] Create `Nora.Channels.SMS` facade module that reads `config :nora, :sms_provider` and delegates
- [x] Create `NoraWeb.Webhooks.TwilioController` to receive inbound SMS via Twilio webhook
- [x] Validate Twilio request signatures for security
- [x] On inbound: look up user by phone number, process through Orchestrator, send response back
- [x] On outbound: use Twilio API to send SMS to the user's phone number
- [x] Store all conversations (inbound and outbound) in the `conversations` table
- [x] Handle unknown phone numbers gracefully (ignore or respond with "I don't recognize this number")
- [x] Configure Twilio credentials via environment variables
- [x] Set up Mox mock: `Nora.Channels.MockSMS` for `Nora.Channels.SMSProvider`

**Testing:**
- [x] Inbound webhook processes a message and returns TwiML response
- [x] User is correctly identified by phone number
- [x] Outbound `send_message/2` successfully sends via Twilio API (mock in tests)
- [x] Unknown phone numbers are handled without crashing
- [x] Conversations are persisted with correct channel (`:sms`), direction, and user_id
- [x] Twilio signature validation rejects forged requests

---

### 1.9 Basic LiveView Dashboard Shell

**Context:** Create the shell of the LiveView dashboard. For Layer 1, it just shows the user's conversation history and a text input to chat with Nora via the web. Full dashboard sections come in later layers.

**Requirements:**
- [x] Create `NoraWeb.DashboardLive` as the main authenticated LiveView
- [x] Show the current user's recent conversations
- [x] Text input to send a message to Nora (processed via Orchestrator)
- [x] Real-time response display via LiveView (no page refresh)
- [x] Store conversations with channel `:web`
- [x] Navigation shell for future sections (placeholders for: Today, Meals, Family, Approvals, History, Preferences)
- [x] Show configurable assistant name in the header
- [x] Mobile-responsive layout

**Testing:**
- [x] Dashboard loads when authenticated
- [x] Unauthenticated access redirects to login
- [x] Sending a message via the text input shows the assistant's response in real-time
- [x] Conversation history displays correctly
- [x] Navigation links are present (even if they go to placeholder pages)

**Playwright:**
- [x] Authenticated user sees dashboard with conversation history
- [x] Typing a message and submitting shows the assistant's response without page reload
- [x] Navigation shell has links for all planned sections
- [x] Dashboard is usable on mobile viewport (375px width)
- [x] Unauthenticated access redirects to login

---

## Layer 2: Core Agents + Approvals

Nora can take real actions with human approval. Calendar, tasks, and the approval flow.

---

### 2.1 Privacy Engine

**Context:** Before agents can act on data, the Privacy Engine must exist to enforce the three-tier model (shared, private, strategic). Every data access and every response goes through this filter.

**Requirements:**
- [ ] Implement `Nora.Privacy.Engine` as a GenServer
- [ ] Define default privacy rules as a data structure (e.g., `%{calendar: :strategic, email: :private, bills: :shared, ...}`)
- [ ] Create `privacy_rules` table: `user_id`, `data_type`, `tier` (shared/private/strategic), allowing per-user overrides
- [ ] `check_access/3` — given a user, a data item, and the item's owner, return `:allowed`, `:redacted`, or `:denied`
- [ ] `redact/2` — transform private data into its strategic version (e.g., health appointment -> "appointment", work meeting -> "busy")
- [ ] `classify/1` — determine the privacy tier of a data item based on rules
- [ ] Integrate with Orchestrator: all responses pass through privacy check before being sent

**Testing:**
- [ ] Private email content is denied to non-owner
- [ ] Strategic data is redacted appropriately (appointment title hidden, time visible)
- [ ] Shared data is accessible to all household users
- [ ] Custom rules override defaults
- [ ] Bills detected in one user's email are classified as shared

---

### 2.2 Approval Manager: Core Flow

**Context:** The ApprovalManager handles the proposal-approve-execute lifecycle. This step covers the core GenServer, creating approvals, formatting SMS proposals, and handling approve/reject responses.

**Requirements:**
- [ ] Implement `Nora.Approval.Manager` as a GenServer
- [ ] `request_approval/5` — agent name, user_id, action_type, payload, callback_fn -> creates approval record, sends SMS
- [ ] Format SMS with numbered options (1=Approve, 2=Modify, 3=Cancel, 4=Pass to partner)
- [ ] `handle_response/2` — process user's SMS reply (1 or 3)
- [ ] On approval: execute the callback function with the payload
- [ ] On rejection: update status to `:rejected`, send acknowledgment
- [ ] `pending_for_user/1` — list pending approvals for a user
- [ ] Track approval history for the Learning Engine

**Testing:**
- [ ] Creating an approval sends an SMS to the correct user
- [ ] Reply "1" triggers the approval callback and updates status to `:approved`
- [ ] Reply "3" triggers rejection and updates status to `:rejected`
- [ ] Approval state transitions are correct (pending -> approved/rejected)
- [ ] `pending_for_user/1` returns only pending approvals for the given user

---

### 2.3 Approval Manager: Delegation, Modification & Expiration

**Context:** Extend the ApprovalManager with delegation (pass to partner), modification (user adjusts the proposal), and automatic expiration of stale approvals.

**Requirements:**
- [ ] Delegation: reply "4" re-routes the approval to the other household member (new SMS sent, status -> `:delegated`)
- [ ] Modification: reply "2" or freetext -> agent adjusts the proposal and re-sends for re-approval
- [ ] Expiration: Oban worker (`Nora.Approval.ExpirationWorker`) checks for expired approvals every 15 minutes
- [ ] Configurable timeout via `Nora.Config.approval_timeout()` (default: 8 hours)
- [ ] Expired approvals set status to `:expired`, optionally notify the user

**Testing:**
- [ ] Reply "4" delegates to the other household member (new SMS sent)
- [ ] Reply with freetext triggers modification flow — agent adjusts, re-sends
- [ ] Expired approvals are auto-cancelled by the Oban job
- [ ] Delegation correctly identifies the other household member
- [ ] Modification flow: user replies with text, re-approval SMS sent with updated payload

---

### 2.4 OAuth Token Management

**Context:** Multiple agents (Calendar, Email, Asana) need OAuth 2.0 tokens. This step creates a shared OAuth infrastructure — token storage, refresh logic, and the Google OAuth web flow — so agents can focus on their domain logic.

**Requirements:**
- [ ] Create `user_oauth_tokens` table: `user_id`, `provider` (google/asana), `access_token`, `refresh_token`, `token_type`, `expires_at`, `scopes` (jsonb)
- [ ] Write `Nora.Accounts.OAuthToken` schema with changeset and encryption for sensitive fields
- [ ] Implement `Nora.Accounts.get_oauth_token/2` — returns the token for a user + provider, auto-refreshes if expired
- [ ] Implement `Nora.Accounts.store_oauth_token/3` — upserts a token after OAuth callback
- [ ] Implement Google OAuth 2.0 web flow: `NoraWeb.OAuthController` with `authorize/2` and `callback/2`
- [ ] Request scopes: `calendar` and `gmail.readonly` for Google
- [ ] Token refresh via `Req` when `expires_at` is past

**Testing:**
- [ ] OAuth tokens can be stored and retrieved per user + provider
- [ ] Expired tokens trigger automatic refresh (mock the refresh HTTP call)
- [ ] Token refresh updates the stored token in the database
- [ ] OAuth callback stores the token correctly
- [ ] Multiple providers can coexist for the same user (Google + Asana)

---

### 2.5 Calendar Agent: Schema, Queries & Conflict Detection

**Context:** Build the Calendar Agent's data layer and conflict detection first, independent of the Google Calendar API. This lets us TDD the core scheduling logic against the local SQLite cache.

**Requirements:**
- [ ] Implement `Nora.Calendar.Agent` as a GenServer (started in supervision tree)
- [ ] Create `events` table: `user_id`, `google_id`, `title`, `start_time`, `end_time`, `location`, `attendees` (jsonb), `recurrence`, `privacy_tier` (default: `:strategic`), `synced_at`
- [ ] Write `Nora.Calendar.Event` schema with changeset and validations
- [ ] Implement `Nora.Calendar` context module with query functions: `list_events/3` (user, start_date, end_date), `get_event/1`, `create_event/1`, `update_event/2`
- [ ] `query_events/2` public API on the Agent — query local cache for events in a date range
- [ ] `detect_conflicts/3` — check for overlapping events across both users and family members
- [ ] Privacy: work calendar events return as "busy" for non-owner via Privacy Engine

**Testing:**
- [ ] Events can be created, queried, and updated in the local cache
- [ ] `query_events/2` returns events within the date range for the given user
- [ ] `detect_conflicts/3` catches overlapping events for the same user
- [ ] Cross-user conflict detection works (User A's event overlaps with User B's)
- [ ] Privacy: work calendar events are redacted to "busy" for the other user
- [ ] Events outside the queried range are not returned

---

### 2.6 Calendar Agent: Google Calendar Integration & Sync

**Context:** Connect the Calendar Agent to Google Calendar via REST API. Mutations go through the Approval Manager. A sync Oban job keeps the local cache fresh.

**Requirements:**
- [ ] Implement `Nora.Calendar.GoogleAPI` module using `Req` — `create_event/1`, `update_event/2`, `delete_event/1`, `list_events/3`
- [ ] `create_event/2` Agent API — propose event creation (goes through ApprovalManager, executes via GoogleAPI on approval)
- [ ] `update_event/2` Agent API — propose event modification
- [ ] `delete_event/2` Agent API — propose event deletion
- [ ] Sync: Oban worker (`Nora.Calendar.SyncWorker`) periodically pulls events from Google Calendar and upserts into local cache
- [ ] Handle Google Calendar webhook notifications for real-time sync (or polling fallback every 10 minutes)
- [ ] Use `Nora.Accounts.get_oauth_token/2` for auth; handle token refresh on 401

**Testing:**
- [ ] Creating an event goes through approval flow, then creates in Google Calendar on approval (mock GoogleAPI)
- [ ] Sync worker fetches events and upserts into local cache (mock GoogleAPI)
- [ ] OAuth token refresh works when token expires (mock refresh call)
- [ ] GoogleAPI errors return `{:error, reason}` without crashing the agent
- [ ] Deleted events in Google Calendar are removed from local cache during sync

---

### 2.7 Task Agent: Schema & Todoist Integration

**Context:** Build the Task Agent with its local schema and Todoist (personal tasks) integration. Smart routing uses the LLM to classify tasks as personal or work.

**Requirements:**
- [ ] Implement `Nora.Tasks.Agent` as a GenServer
- [ ] Create `tasks` table: `user_id`, `source` (todoist/asana), `external_id`, `title`, `description`, `priority`, `due_date`, `status`, `assigned_to`, `delegated_by`, `privacy_tier` (default: `:private`)
- [ ] Write `Nora.Tasks.Task` schema with changeset
- [ ] Implement `Nora.Tasks.TodoistAPI` via `Req`: create, complete, update, list tasks
- [ ] Smart routing: LLM classifies tasks as personal (-> Todoist) or work (-> Asana) based on content
- [ ] Priority surfacing: expose high-priority due-today tasks for the Briefing Agent
- [ ] Todoist migration: import existing tasks during setup
- [ ] Sync: Oban worker (`Nora.Tasks.SyncWorker`) periodically pulls task updates from Todoist

**Testing:**
- [ ] Creating a personal task routes to Todoist (mock TodoistAPI)
- [ ] Smart routing correctly classifies personal vs work tasks (mock LLM)
- [ ] Priority surfacing correctly identifies urgent due-today tasks
- [ ] Todoist sync updates local cache (mock TodoistAPI)
- [ ] Tasks schema validates required fields and rejects invalid data

---

### 2.8 Task Agent: Asana Integration & Delegation

**Context:** Add Asana (work tasks) integration and inter-user task delegation to the Task Agent.

**Requirements:**
- [ ] Implement `Nora.Tasks.AsanaAPI` via `Req`: create, update status, list tasks
- [ ] Creating a work task routes to Asana via smart routing
- [ ] `delegate_task/3` — assign a task to the other household member (goes through approval)
- [ ] `who_is_handling/1` — query task ownership across both users
- [ ] Sync: extend `Nora.Tasks.SyncWorker` to also pull from Asana
- [ ] Privacy: work tasks (Asana) are private by default

**Testing:**
- [ ] Creating a work task routes to Asana (mock AsanaAPI)
- [ ] Task delegation sends approval SMS to the target user
- [ ] `who_is_handling/1` returns correct ownership information
- [ ] Asana sync updates local cache (mock AsanaAPI)
- [ ] Privacy: work tasks are not visible to the other user

---

### 2.9 Orchestrator Routing to Agents

**Context:** Now that agents exist, the Orchestrator needs to route parsed intents to the correct agent and handle the response/approval cycle.

**Requirements:**
- [ ] Update Orchestrator to maintain a registry of available agents and their domains
- [ ] Route `domain: :calendar` intents to `Nora.Calendar.Agent`
- [ ] Route `domain: :task` intents to `Nora.Tasks.Agent`
- [ ] Handle the approval lifecycle: agent proposes -> ApprovalManager sends -> user responds -> agent executes
- [ ] Support multi-step flows: "Schedule a meeting with Sarah" -> Orchestrator asks for time -> user responds -> Calendar Agent creates
- [ ] Handle `target_user: :partner` for delegation requests
- [ ] Error handling: if an agent is down, respond gracefully

**Testing:**
- [ ] "Schedule a meeting tomorrow at 2pm" routes to Calendar Agent
- [ ] "Add buy groceries to my todo list" routes to Task Agent
- [ ] "Ask [partner] to pick up Jake" routes to Task Agent with delegation
- [ ] Multi-step flows maintain context across messages
- [ ] Agent failures produce friendly error messages, not crashes

---

## Layer 3: Email + Family + Meals

Nora becomes proactive and household-aware.

---

### 3.1 Email Agent: Schema, VIP System & Polling

**Context:** Set up the Email Agent's data layer, VIP sender management, and Gmail polling infrastructure. This step connects to Gmail and fetches emails but doesn't classify them yet.

**Requirements:**
- [ ] Implement `Nora.Email.Agent` as a GenServer
- [ ] Create `emails` table: `user_id`, `gmail_id`, `from`, `to`, `subject`, `snippet`, `tier` (1/2/3/ignored), `action_items` (jsonb), `needs_reply` (boolean), `last_reply_at`, `processed_at`
- [ ] Create `vip_senders` table: `user_id`, `email_address`, `name`, `tier_override`
- [ ] Write schemas with changesets for both tables
- [ ] Implement Gmail API client (`Nora.Email.GmailAPI`) with `gmail.readonly` scope via `Req`
- [ ] Email polling: Oban recurring job (`Nora.Email.PollWorker`, every 5 minutes) fetches new emails since last poll
- [ ] VIP sender CRUD: `Nora.Email.VIP` module for managing the VIP list
- [ ] Create ETS-based sender classification cache (`Nora.Email.SenderCache`) — known senders skip LLM classification
- [ ] Store fetched emails in the `emails` table with tier initially unset

**Testing:**
- [ ] Emails can be fetched from Gmail API (mock GmailAPI)
- [ ] Polling job runs and processes only new emails since last poll
- [ ] VIP senders can be added, queried, and removed
- [ ] Sender cache stores and retrieves classifications
- [ ] Email schema validates required fields

---

### 3.2 Email Agent: Triage Pipeline & Tier Handling

**Context:** Build the classification pipeline that assigns tiers to emails. VIP senders and cached senders skip the LLM. Unknown senders are classified by the fast/cheap triage LLM. Tier 1 triggers immediate SMS.

**Requirements:**
- [ ] Triage pipeline: for each new email -> check VIP list -> check sender cache -> LLM classification (triage model) -> store tier
- [ ] VIP sender emails are always Tier 1 or 2 regardless of content
- [ ] Known newsletter/spam senders in the cache skip LLM entirely (classified as Tier 3 or ignored)
- [ ] Use the triage LLM model (`Config.llm_triage_provider/0`) for classification — cheaper than the full model
- [ ] Gmail category pre-filter: use Google's own labels (Promotions, Social, Updates) as a first pass
- [ ] Tier 1 handling: immediately send SMS alert to the user
- [ ] Tier 2 handling: flag for inclusion in morning briefing
- [ ] Update sender cache after each classification
- [ ] Privacy: email content stays private to the owning user

**Testing:**
- [ ] VIP sender emails are classified as Tier 1
- [ ] Tier 1 emails trigger immediate SMS (mock SMS provider)
- [ ] Known newsletter senders in cache skip LLM classification (cached as Tier 3)
- [ ] Unknown senders are classified via the triage LLM (mock LLM)
- [ ] Email content is never exposed to the non-owning user
- [ ] Sender cache is updated after classification

---

### 3.3 Email Agent: Action Items & Reply Tracking

**Context:** Extract actionable items from emails and propose them as tasks. Track email threads awaiting a reply and nudge after the configured threshold.

**Requirements:**
- [ ] Action item extraction: use the standard LLM to identify actionable items from Tier 1/2 emails
- [ ] Propose extracted action items as tasks via `Nora.Tasks.Agent` (goes through approval)
- [ ] Bills detected in emails are classified as shared data and surfaced to both users
- [ ] Reply tracking: detect threads where the user's last message is outbound with no response
- [ ] Nudge after configurable threshold (default: 3 days) — "Still no reply from X about Y — want me to add a follow-up task?"
- [ ] Cost optimization: only run full LLM extraction on Tier 1 and Tier 2 emails

**Testing:**
- [ ] Action items are extracted from emails and proposed as tasks (mock LLM)
- [ ] Bills detected in emails are classified as shared data
- [ ] Reply tracking correctly identifies awaiting-reply threads
- [ ] Nudge fires after 3 days of no reply (mock time)
- [ ] Tier 3 emails do not trigger action item extraction

---

### 3.4 Family Coordinator Agent

**Context:** Tracks family member schedules, kids' activities, and logistics. Cross-references with Calendar Agent for conflict detection. Parses school emails for important information.

**Requirements:**
- [ ] Implement `Nora.Family.Agent` as a GenServer
- [ ] Create `family_members` table: `name`, `relationship`, `school`, `grade`, `dietary_constraints` (jsonb), `notes`
- [ ] Create `family_activities` table: `member_id`, `name`, `day_of_week`, `start_time`, `end_time`, `location`, `recurrence`, `notes`
- [ ] Cross-schedule conflict detection: alert when two family members have overlapping commitments requiring the same parent
- [ ] School email parsing: subscribe to Email Agent events, use LLM to extract school-related information (permission slips, schedule changes, early dismissals)
- [ ] Permission slip tracking: create tasks with due dates when detected
- [ ] Snow day / closure monitoring: flag school closure emails as Tier 1
- [ ] Setup wizard: collect family member info during initial configuration

**Testing:**
- [ ] Family members can be added and queried
- [ ] Activities can be created with recurrence
- [ ] Conflict detection identifies overlapping commitments
- [ ] School email parsing correctly extracts permission slip deadlines
- [ ] School closure emails trigger immediate SMS
- [ ] Family member data is shared (accessible to both users)

---

### 3.5 Meal Planner Agent: Schema & Meal Planning

**Context:** Build the Meal Planner's data layer and LLM-powered meal plan generation. Dietary constraints are collected per family member.

**Requirements:**
- [ ] Implement `Nora.Meals.Agent` as a GenServer
- [ ] Create `meals` table: `date`, `meal_type` (breakfast/lunch/dinner), `recipe_name`, `description`, `servings`, `notes`, `rating` (nullable), `created_by`
- [ ] Create `dietary_constraints` table: `family_member_id` or `user_id`, `constraint_type` (allergy/preference/restriction), `description`
- [ ] Write schemas with changesets for both tables
- [ ] Weekly meal plan generation via LLM, respecting all dietary constraints
- [ ] Weather-aware suggestions: query WeatherService for meal context (hearty meals on cold days)
- [ ] Meal plan and dietary constraints are shared data

**Testing:**
- [ ] Meal plan generation respects dietary constraints (mock LLM)
- [ ] Meals can be created, queried by date range, and updated
- [ ] Dietary constraints can be added per family member and per user
- [ ] Meal plan is accessible to both users (shared data)
- [ ] Meal schema validates required fields

---

### 3.6 Meal Planner Agent: Grocery Lists & Ratings

**Context:** Auto-generate grocery lists from the meal plan, manage staple items, and collect meal ratings for preference learning.

**Requirements:**
- [ ] Create `grocery_items` table: `meal_id` (nullable for staples), `ingredient`, `quantity`, `unit`, `checked` (boolean), `is_staple` (boolean), `store` (optional)
- [ ] Grocery list auto-generation from meal plan — consolidated and deduplicated across all meals in the week
- [ ] Staples list: always-needed items auto-added to every grocery run
- [ ] Duplicate ingredient merging (e.g., two recipes needing onions -> one combined entry)
- [ ] Meal rating: after dinner, SMS asks for thumbs up/down, stores for preference learning
- [ ] Grocery list is shared data

**Testing:**
- [ ] Grocery list consolidates ingredients across multiple meals
- [ ] Staple items appear on every grocery list
- [ ] Duplicate grocery items are merged with combined quantities
- [ ] Meal ratings are stored and accessible
- [ ] Grocery items can be checked off (`:checked` field)

---

### 3.7 Briefing Agent

**Context:** Scheduled Oban job that compiles a personalized morning briefing for each user. Queries all domain agents for relevant information.

**Requirements:**
- [ ] Implement `Nora.Services.Briefing` as an Oban worker
- [ ] Schedule per-user based on their configured `briefing_time` and `timezone`
- [ ] Query `Nora.Calendar.Agent` for today's events
- [ ] Query `Nora.Tasks.Agent` for high-priority / due-today tasks
- [ ] Query `Nora.Email.Agent` for Tier 2 email highlights
- [ ] Query `Nora.Meals.Agent` for tonight's dinner
- [ ] Query `Nora.Family.Agent` for family logistics
- [ ] Query `Nora.Services.Weather` for today's forecast (if available, graceful fallback if not)
- [ ] Check for cross-schedule conflicts and include warnings
- [ ] Format as a concise SMS with emoji section headers
- [ ] Send via `Nora.Channels.SMS.send_message/2`
- [ ] Use LLM to generate natural-language briefing from structured data

**Testing:**
- [ ] Briefing job runs at the configured time per user
- [ ] Briefing includes calendar events, tasks, weather, dinner, and family logistics
- [ ] Conflict warnings are included when detected
- [ ] Each user gets their own personalized briefing (different events, tasks)
- [ ] Shared items (family logistics, dinner) appear in both briefings
- [ ] SMS is concise and well-formatted (under 1600 chars)

---

### 3.8 LifeAdmin Queue

**Context:** A cross-cutting system that all agents feed into. Captures obligations that aren't urgent yet but will be — the radar for things that need doing.

**Requirements:**
- [ ] Create `life_admin_items` table: `source_agent`, `description`, `deadline`, `assigned_user_id` (nullable), `status` (pending/in_progress/completed/expired), `escalation_rules` (jsonb), `created_at`, `completed_at`
- [ ] Implement `Nora.LifeAdmin` context with CRUD operations
- [ ] Agents can insert items: `LifeAdmin.add_item/1`
- [ ] Nudge scheduling: Oban job (`Nora.LifeAdmin.NudgeWorker`, every hour) evaluates items and sends reminders at appropriate times
- [ ] Escalation: items approaching deadline get more frequent/urgent nudges
- [ ] Completion tracking: items can be marked done via SMS reply or dashboard
- [ ] Integration points: EmailAgent adds RSVPs, permission slips; FinanceAgent adds bill due dates; SocialAgent adds birthdays; HealthAgent adds appointment reminders

**Testing:**
- [ ] Items can be added by any agent
- [ ] Nudges are sent at appropriate intervals before deadline
- [ ] Escalation increases urgency as deadline approaches
- [ ] Completed items are marked and no longer nudge
- [ ] Items appear on the LiveView dashboard

---

## Layer 4: Life Management

Health, finances, social, and routines round out Nora's capabilities.

---

### 4.1 Health & Wellness Agent

**Context:** Tracks health appointments, medications, and preventive care for all family members. Data is private by default with strategic surfacing on the shared calendar.

**Requirements:**
- [ ] Implement `Nora.Health.Agent` as a GenServer
- [ ] Create `health_records` table: `user_id` or `family_member_id`, `record_type` (appointment/medication/preventive), `description`, `provider`, `last_date`, `next_date`, `frequency_days`, `reminder_config` (jsonb), `privacy_tier` (default: private)
- [ ] Preventive care nudges: "It's been 11 months since your last dentist visit"
- [ ] Medication reminders via SMS at configured times
- [ ] Prescription refill tracking: cycle-based reminders
- [ ] Appointment tracking: integrates with CalendarAgent, shows as "appointment" on shared calendar
- [ ] Feed into LifeAdmin queue for upcoming appointments and refills

**Testing:**
- [ ] Preventive care nudges fire at the correct interval
- [ ] Medication reminders send SMS at the configured time
- [ ] Refill reminders fire based on cycle length
- [ ] Health appointments appear on shared calendar as "appointment" (no details)
- [ ] Health data is private to the owning user on the dashboard

---

### 4.2 Finance Agent

**Context:** Lightweight bill and subscription tracking. Detects bills from email, monitors subscriptions, tracks due dates. Bills are shared data visible to both users.

**Requirements:**
- [ ] Implement `Nora.Finance.Agent` as a GenServer
- [ ] Create `bills` table: `detected_in_user_id`, `payee`, `amount`, `due_date`, `status` (pending/paid/overdue), `source_email_id`, `privacy_tier` (default: shared)
- [ ] Create `subscriptions` table: `service_name`, `amount`, `frequency` (monthly/annual), `last_charged_date`, `next_renewal_date`, `detected_in_user_id`, `price_history` (jsonb)
- [ ] Bill detection: subscribe to EmailAgent, use LLM to identify bills and extract amount + due date
- [ ] Subscription detection: identify recurring charges from email patterns
- [ ] Price change alerts: "Netflix went up from $15 to $23"
- [ ] Due date reminders: feed into LifeAdmin queue and morning briefing
- [ ] Bills visible to both users regardless of which inbox detected them

**Testing:**
- [ ] Bills are detected from email receipts/invoices
- [ ] Due date reminders appear in morning briefing
- [ ] Subscription price changes trigger alerts
- [ ] Bills are shared data — both users can see them
- [ ] Overdue bills are escalated

---

### 4.3 Social Agent

**Context:** Manages birthdays, RSVPs, gift tracking, and event planning for the family's social life.

**Requirements:**
- [ ] Implement `Nora.Social.Agent` as a GenServer
- [ ] Create `contacts` table: `name`, `relationship`, `birthday`, `anniversary`, `dietary_preferences`, `notes`
- [ ] Create `gifts` table: `contact_id`, `occasion`, `date`, `description`, `well_received` (boolean), `notes`
- [ ] Create `rsvps` table: `event_name`, `source_email_id`, `host`, `date`, `deadline`, `status` (pending/accepted/declined), `user_id`
- [ ] Birthday reminders: configurable advance notice (e.g., 1 week before)
- [ ] Birthday -> suggest adding "buy gift" task, referencing gift history
- [ ] RSVP tracking: EmailAgent detects invitations, SocialAgent tracks deadlines
- [ ] Gift memory: "Last year you got Sarah the cookbook, she loved it"
- [ ] Event planning: when hosting, suggest menus based on guest dietary preferences
- [ ] Feed birthdays and RSVP deadlines into LifeAdmin queue

**Testing:**
- [ ] Birthday reminders fire at the configured advance notice
- [ ] Gift history is tracked and queryable
- [ ] RSVP deadlines are detected from emails and tracked
- [ ] Overdue RSVPs trigger escalated reminders
- [ ] Event planning considers guest dietary preferences
- [ ] Contact data is shared

---

### 4.4 Routines & Habits Agent

**Context:** Supports family routines (morning checklists, weekly rhythms) and personal habit tracking (exercise goals, etc.) with smart backoff to avoid nagging.

**Requirements:**
- [ ] Implement `Nora.Routines.Agent` as a GenServer
- [ ] Create `routines` table: `name`, `schedule` (cron-like or day/time), `checklist_items` (jsonb), `assigned_users` (jsonb), `active` (boolean)
- [ ] Create `habits` table: `user_id`, `name`, `goal_frequency` (e.g., "3x/week"), `current_streak`, `best_streak`, `active`, `backoff_count` (int)
- [ ] Create `habit_entries` table: `habit_id`, `date`, `completed` (boolean), `notes`
- [ ] Routine SMS: send checklist at the configured time ("Kids' lunches packed? Backpacks ready?")
- [ ] Habit check-ins: light SMS accountability ("Did you get that walk in today? Reply Y/N")
- [ ] Weekly habit summaries: "You hit your walking goal 3 of the last 4 weeks"
- [ ] Smart backoff: if check-ins ignored 5x consecutively, ask "Want me to pause reminders?"
- [ ] If user says yes to pause, set `active: false` until they re-enable
- [ ] Streak tracking and display on dashboard

**Testing:**
- [ ] Routine SMS sends at the configured time with the correct checklist
- [ ] Habit check-in records Y/N responses correctly
- [ ] Streak calculation is correct (consecutive completions)
- [ ] Backoff triggers after 5 ignored check-ins
- [ ] Pause request sets habit to inactive
- [ ] Weekly summary correctly reports completion rate
- [ ] Habits are private (per-user)

---

### 4.5 Weather Service

**Context:** A lightweight GenServer that polls a weather API and caches the forecast. Other agents query it for context (briefings, meal planning, scheduling).

**Requirements:**
- [ ] Implement `Nora.Services.Weather` as a GenServer
- [ ] Poll weather API (OpenWeatherMap or NWS) on startup and via Oban recurring job (every 6 hours)
- [ ] Cache current conditions and 7-day forecast in GenServer state
- [ ] `get_today/0` — returns today's forecast (high, low, conditions, precipitation chance)
- [ ] `get_forecast/1` — returns forecast for a specific date
- [ ] `get_alerts/0` — returns active weather alerts (severe weather, freeze warnings)
- [ ] Configure location via `config :nora, :location, %{lat: ..., lon: ...}`
- [ ] Expose weather data to: BriefingAgent, MealPlannerAgent, CalendarAgent, FamilyCoordinatorAgent

**Testing:**
- [ ] Weather data is fetched and cached on startup
- [ ] `get_today/0` returns current forecast
- [ ] `get_forecast/1` returns forecast for a future date
- [ ] Cache is refreshed by the Oban job
- [ ] API errors don't crash the GenServer (use stale cache)
- [ ] Weather context is included in morning briefings

---

### 4.6 LiveView Dashboard: Today, Approvals & History

**Context:** Build the core dashboard sections that users interact with daily. These are the most frequently used views.

**Requirements:**
- [ ] **Today view:** Calendar events, tasks, family schedule at a glance
- [ ] **Approval queue:** Pending actions with approve/modify/reject/delegate buttons (interactive, not just display)
- [ ] **History:** Log of all actions, requests, and approvals with filtering
- [ ] Real-time updates via Phoenix PubSub — subscribe to `calendar:#{user_id}`, `tasks:#{user_id}`, `approvals:#{user_id}`
- [ ] Privacy enforcement: personal data only visible to the owning user
- [ ] Mobile-responsive layout
- [ ] End-of-day recap section (tomorrow preview, what was accomplished today)

**Testing:**
- [ ] Today view loads with real calendar, task, and family data
- [ ] Approvals can be acted on (approve/reject/delegate) from the dashboard
- [ ] PubSub updates reflect in real-time (no page refresh needed)
- [ ] Privacy is enforced — User A cannot see User B's private data
- [ ] History view shows correct entries with working filters

**Playwright:**
- [ ] Today view renders calendar events, tasks, and family schedule
- [ ] Approval queue buttons (approve/reject/delegate) work and update the list
- [ ] History view loads and filters work (by date, by type)
- [ ] Real-time update: a new approval appears without page refresh
- [ ] User A cannot see User B's private data on the Today view
- [ ] End-of-day recap section displays correctly

---

### 4.7 LiveView Dashboard: Meals, Family & LifeAdmin

**Context:** Build the household-oriented dashboard sections. These display shared data visible to both users.

**Requirements:**
- [ ] **Meal planner:** Weekly plan with grocery list, inline editing
- [ ] **Family board:** Each family member's schedule and upcoming activities
- [ ] **LifeAdmin radar:** Upcoming obligations, deadlines, things on the horizon
- [ ] Grocery list items can be checked off inline
- [ ] Subscribe to `household:shared` PubSub topic for real-time updates
- [ ] Mobile-responsive layout

**Testing:**
- [ ] Meal planner displays the weekly plan and allows inline editing
- [ ] Grocery list items can be checked off inline
- [ ] Family board shows per-member schedules
- [ ] LifeAdmin radar shows upcoming items sorted by urgency
- [ ] PubSub updates reflect in real-time

**Playwright:**
- [ ] Meal planner displays weekly plan and supports inline editing
- [ ] Grocery list items can be checked off
- [ ] Family board shows per-member schedules
- [ ] LifeAdmin radar lists obligations sorted by urgency
- [ ] Both users see the same shared data

---

### 4.8 LiveView Dashboard: Health, Finance, Social, Habits & Preferences

**Context:** Build the remaining dashboard sections — personal views (health, habits, preferences) and shared views (finance, social).

**Requirements:**
- [ ] **Bills & subscriptions:** Shared financial overview with due dates and status
- [ ] **Contacts:** Birthday list, gift history, upcoming RSVPs
- [ ] **Habits & routines:** Streaks, completion tracking, routine management (per-user, private)
- [ ] **Learned preferences:** View and edit what the assistant has learned (per user, private)
- [ ] Privacy enforcement: habits and preferences only visible to the owning user
- [ ] Preferences can be edited and deleted
- [ ] Mobile-responsive layout

**Testing:**
- [ ] Bills section shows shared financial data to both users
- [ ] Contacts section shows birthdays and gift history
- [ ] Habits section shows streaks and is private to the owning user
- [ ] Preferences can be viewed, edited, and deleted
- [ ] Dashboard is usable on mobile viewports

**Playwright:**
- [ ] Bills section displays shared financial data to both users
- [ ] Contacts section shows birthdays and gift history
- [ ] Habits section is private — User A cannot see User B's habits
- [ ] Preferences can be viewed, edited, and deleted
- [ ] Dashboard sections render correctly on mobile viewport (375px width)

---

## Layer 5: Intelligence + Home Display

Nora gets smarter and gets a physical presence in the home.

---

### 5.1 Transcription Pipeline (Pythonx + faster-whisper)

**Context:** Enable voice input from the iPhone action button. Audio is sent to the Phoenix API, transcribed by faster-whisper via Pythonx, then processed by the Orchestrator.

**Requirements:**
- [ ] Define `Nora.Channels.TranscriptionProvider` behaviour with callback: `transcribe/2`
- [ ] Implement `Nora.Channels.Transcription.OpenAI` using Req to call OpenAI Whisper API
- [ ] Install faster-whisper Python package and configure Pythonx
- [ ] Implement `Nora.Channels.Transcription.Local` wrapping Pythonx calls to faster-whisper
- [ ] Create `Nora.Channels.Transcription` facade that reads config and delegates
- [ ] `transcribe/1` — accepts audio binary (WAV/M4A), returns `{:ok, text}` or `{:error, reason}`
- [ ] Configurable model size: `config :nora, :whisper_model, "base"` (tiny/base/small)
- [ ] Update the API endpoint to accept multipart audio uploads
- [ ] Pipeline: receive audio -> transcribe -> pass text to Orchestrator -> return response
- [ ] Update iPhone Shortcut documentation for audio recording + upload
- [ ] Fallback: if local transcription fails, optionally call OpenAI Whisper API
- [ ] Set up Mox mock: `Nora.Channels.MockTranscription` for the behaviour

**Testing:**
- [ ] Audio file is transcribed to text correctly (mock transcription provider)
- [ ] Different audio formats (WAV, M4A) are handled
- [ ] Transcription errors return graceful fallback
- [ ] API endpoint accepts multipart audio and returns text response
- [ ] Configurable model size works (switching between tiny/base/small)
- [ ] End-to-end: record audio -> upload -> transcribe -> Orchestrator -> response

---

### 5.2 Learning Engine

**Context:** The intelligence layer that makes the assistant smarter over time. Preference learning, pattern recognition, and predictive nudges. Uses event sourcing and periodic LLM-assisted analysis.

**Requirements:**
- [ ] Implement `Nora.Intelligence.LearningEngine` as a GenServer
- [ ] **Preference learning:** Track approval/rejection patterns, meal ratings, scheduling choices per user. Store in `preferences` table with confidence scores. Confidence increases with consistent signals, decays over time.
- [ ] **Pattern recognition:** Oban job (`Nora.Intelligence.PatternWorker`, daily at 3 AM) periodically analyzes recent interactions for recurring behaviors. "You order takeout every other Friday." Store recognized patterns in `preferences` with category `:pattern`.
- [ ] **Predictive nudges:** Evaluate LifeAdmin items, seasonal context, and historical patterns to generate proactive suggestions. "School break next week — you haven't booked childcare."
- [ ] **LLM-assisted reflection:** Periodic Oban job batches recent interactions and asks the LLM "What patterns do you see?" Results are stored as candidate preferences for review.
- [ ] **Seasonal/temporal awareness:** Simple module that knows about seasons, holidays, school calendar, and annual patterns. Triggers contextual awareness in agents.
- [ ] **Moderate aggressiveness:** Act on medium-confidence preferences, learn from corrections. Low confidence triggers clarification.
- [ ] **Transparency:** All learned preferences viewable and editable on the dashboard
- [ ] Agents query the LearningEngine before making suggestions: `LearningEngine.get_preferences(user_id, :meal)`
- [ ] Reasoning transparency: include brief explanations when suggestions are based on learned preferences

**Testing:**
- [ ] Repeatedly approving similar actions increases confidence for that preference
- [ ] Rejecting a previously learned preference decreases confidence
- [ ] Pattern recognition identifies recurring behaviors from interaction history
- [ ] Predictive nudges fire at appropriate times
- [ ] Preferences are viewable and editable via dashboard
- [ ] Deleted preferences are respected (not re-learned immediately)
- [ ] Seasonal awareness triggers at appropriate times (September -> back-to-school)

---

### 5.3 Family Home Display

**Context:** A dedicated always-on display on a Raspberry Pi connected to a kitchen TV. Shows only shared, family-level information. Chromium kiosk mode, auto-refreshing via LiveView.

**Requirements:**
- [ ] Create `NoraWeb.HomeDashboardLive` — a separate LiveView optimized for TV display
- [ ] No authentication required (local network only, shared data only)
- [ ] **Today's schedule:** Per-family-member columns showing the day's events
- [ ] **Weather widget:** Current conditions + today's forecast, prominent display
- [ ] **Tonight's dinner:** From the meal plan, large and visible
- [ ] **Active task assignments:** "Keith: pick up Jake 3:15 / Mom: grocery run after work"
- [ ] **Event countdowns:** "Emma's recital in 3 days"
- [ ] **Family message board:** Either user or the assistant can post notes
- [ ] Create `messages` table: `user_id`, `content`, `posted_at`, `expires_at`
- [ ] Real-time updates via PubSub (`home_display` topic) — any agent change reflects instantly
- [ ] Night mode: dim display / clock-only after configurable time, wake with morning briefing
- [ ] Design for glanceability: large text, color coding, high contrast, no interaction needed
- [ ] Only show shared data — never private information
- [ ] Document Raspberry Pi setup: Chromium kiosk config, autostart, URL pointing to `nora.local/dashboard/home`

**Testing:**
- [ ] Home display loads without authentication
- [ ] All six sections display correct data
- [ ] PubSub updates reflect in real-time
- [ ] No private data is ever displayed
- [ ] Night mode activates at configured time
- [ ] Message board: messages can be posted from the main dashboard and appear on the home display
- [ ] Layout is readable from across a room (large fonts, high contrast)

**Playwright:**
- [ ] Home display loads at `/dashboard/home` without authentication
- [ ] All six sections (schedule, weather, dinner, tasks, countdowns, message board) render
- [ ] No private data appears on the home display
- [ ] A message posted from the main dashboard appears on the home display
- [ ] Night mode activates (verify CSS class or visibility change)

---

### 5.4 Open Source: Setup Wizard

**Context:** The first-run experience for new installations. A LiveView flow that collects all the configuration needed to get the assistant running.

**Requirements:**
- [ ] Create `NoraWeb.SetupWizardLive` — a multi-step LiveView form
- [ ] Step 1: Assistant name and personality preferences
- [ ] Step 2: Household members — names, phone numbers, email addresses, timezones
- [ ] Step 3: API keys — LLM provider, Twilio, Google OAuth, weather
- [ ] Step 4: Integrations — Todoist API token, Asana access token (optional)
- [ ] Step 5: Family members — kids/dependents with names, schools, dietary constraints
- [ ] Step 6: VIP email senders per user
- [ ] Step 7: Briefing times per user, location for weather
- [ ] Wizard creates user accounts, stores config, and redirects to the dashboard
- [ ] Only accessible on first run (no existing users in the database)
- [ ] Validate API keys by making test calls where possible

**Testing:**
- [ ] Setup wizard completes successfully and creates user accounts
- [ ] Wizard is only accessible when no users exist
- [ ] All configuration is correctly stored after completion
- [ ] Invalid API keys are caught and reported
- [ ] Wizard redirects to dashboard after completion

**Playwright:**
- [ ] Fresh install (no users) shows the setup wizard at first visit
- [ ] Completing all wizard steps creates users and redirects to dashboard
- [ ] Wizard validates required fields and shows errors for missing data
- [ ] Invalid API keys show validation errors
- [ ] Wizard is not accessible after setup is complete (redirects to dashboard)

---

### 5.5 Open Source: Docker, Documentation & Release

**Context:** Prepare for open source release with deployment tooling, comprehensive documentation, and a contributing guide.

**Requirements:**
- [ ] **Docker setup:** Dockerfile and docker-compose.yml for easy deployment
- [ ] **Raspberry Pi docs:** Step-by-step guide for setting up the home display
- [ ] **iPhone Shortcut docs:** Step-by-step guide for configuring the action button shortcut (text and audio modes)
- [ ] **Apply license:** AGPL (resolved)
- [ ] **Contributing guide:** CONTRIBUTING.md with development setup, testing, and PR guidelines
- [ ] **Seed data:** Optional seed data for development/demo purposes
- [ ] **Environment variable documentation:** All required env vars documented with examples in `.env.example`
- [ ] **Configuration documentation:** Document all config options in README and config files
- [ ] **README:** Comprehensive project overview, quick start, architecture summary

**Testing:**
- [ ] Docker build succeeds and application starts
- [ ] All config options have defaults and documentation
- [ ] README is comprehensive and accurate
- [ ] `.env.example` covers all required and optional env vars
- [ ] Fresh clone -> setup wizard -> working assistant in under 30 minutes

---

## Open Questions (Resolve During Implementation)

These items from the spec need decisions before or during implementation:

- [ ] **Hosting environment:** VPS, home server, or cloud? Affects Whisper model size and email polling frequency.
- [ ] **Dietary constraints details:** Gather specific allergies, preferences, and per-family-member needs before building Meal Planner.
- [ ] **Whisper model size:** tiny/base/small — depends on hosting hardware. Test all three for latency/accuracy tradeoff.
- [ ] **Morning briefing default times:** Confirm preferred times for both users.
- [ ] **VIP sender initial list:** Gather from both users before building Email Agent.
- [ ] **Relationship graph / personal CRM:** Deferred to post-v1. Revisit after core is stable.

## Resolved Questions

- [x] **Approval timeout:** 8 hours.
- [x] **Email polling frequency:** Every 5 minutes.
- [x] **Reply tracking threshold:** 3 days.
- [x] **Habit backoff threshold:** 5 consecutive ignores.
- [x] **Open source license:** AGPL.
- [x] **Dashboard auth for home display:** No auth (local network only, shared data only).
