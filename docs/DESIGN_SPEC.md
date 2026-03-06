FAMILY ASSISTANT

**Nora**

Design Specification & Architecture Document

Version 2.0 --- March 2026

*A semi-autonomous, multi-agent family assistant*

*built with Elixir/Phoenix on the BEAM*

Multi-user • Privacy-aware • Open source ready

*Name is configurable --- "Nora" is the default*

**1. Executive Summary**

Nora is a semi-autonomous family assistant built with Elixir and Phoenix
on the BEAM. Designed for busy households juggling work, family, and
life admin, Nora uses specialized AI-powered agents to handle
scheduling, task management, meal planning, family coordination, email
triage, health tracking, finances, social obligations, and daily
routines.

Nora is a multi-user system with a three-tier privacy model: fully
shared household data, private personal data, and strategically surfaced
information that crosses the boundary intelligently. Both partners have
equal access and independent communication channels.

The system receives input through three channels: Twilio SMS, a Phoenix
LiveView dashboard, and an iPhone action button shortcut with
server-side voice transcription via faster-whisper. A dedicated family
home display runs on a Raspberry Pi connected to a kitchen TV, providing
an always-on glanceable view of the family's day.

Nora has a warm, efficient, and slightly witty personality. She explains
her reasoning when it isn't obvious, but keeps things concise when the
context is clear. Her name and personality are configurable for open
source distribution.

+-----------------------------------------------------------------------+
| **Core Design Principles**                                            |
|                                                                       |
| 1.  **Semi-autonomous:** Proposes actions, human approves before      |
|     execution                                                         |
|                                                                       |
| 2.  **Multi-user:** Equal-access family members with independent      |
|     channels                                                          |
|                                                                       |
| 3.  **Three-tier privacy:** Shared, private, and strategically        |
|     surfaced data                                                     |
|                                                                       |
| 4.  **Agent-per-domain:** Each concern handled by an independent      |
|     supervised process                                                |
|                                                                       |
| 5.  **LLM-flexible:** Provider-agnostic LLM layer behind an Elixir    |
|     behaviour                                                         |
|                                                                       |
| 6.  **Progressive intelligence:** Learns preferences and anticipates  |
|     needs over time                                                   |
|                                                                       |
| 7.  **Open source ready:** Configurable name, personality, and setup  |
|     wizard                                                            |
+-----------------------------------------------------------------------+

**2. Multi-User Architecture**

**2.1 User Model**

Nora supports multiple equal-access users within a household. Each user
has their own OAuth tokens, email connections, personal preferences, SMS
channel, and private data space. There is no primary/secondary
distinction --- all users have identical capabilities.

-   **Independent SMS channels:** Each user communicates with Nora via
    Twilio on their own phone. Conversations are private to each user.

-   **Personalized briefings:** Each user receives their own morning
    briefing at their preferred time, containing their personal schedule
    plus shared household items.

-   **Shared dashboard access:** Both users can log into the LiveView
    dashboard and see shared + their personal views.

-   **Per-user preferences:** Learning and preferences are tracked per
    user --- meal preferences, notification timing, habit goals.

**2.2 Three-Tier Privacy Model**

Every piece of data in Nora is classified into one of three privacy
tiers:

  --------------- --------------------------- ------------------------------
  **Tier**        **Description**             **Examples**

  **Shared**      Fully visible to all        Family calendar, kids'
                  household members           schedules, bills, meal plans,
                                              grocery lists, shared tasks,
                                              home maintenance

  **Private**     Only visible to the owning  Personal email content, work
                  user                        tasks (Asana), health details,
                                              medications, personal to-dos,
                                              gift planning

  **Strategic**   Shared result derived from  Bills detected in private
                  private source              email → shared amount/due
                                              date. Work meetings → "busy"
                                              on shared calendar. Health
                                              appointments → "appointment"
                                              without details.
  --------------- --------------------------- ------------------------------

Default privacy rules ship with the app. Either user can adjust rules
from the dashboard (e.g., "share my work calendar as busy/free only").
Nora strictly enforces these boundaries across all channels.

**2.3 Task Delegation Between Users**

Nora can facilitate task delegation between household members:

-   **Direct delegation:** "Nora, ask Keith to pick up Jake today" →
    Nora texts Keith via his private channel with an approval request.

-   **Ownership visibility:** "Who's handling the electric bill?" → Nora
    knows who has it assigned and its status.

-   **Approval forwarding:** If an approval is better suited for the
    other user, Nora can reroute it. "Electric bill detected in Keith's
    email --- Keith, want to handle it or pass to \[partner\]?"

**3. System Architecture**

**3.1 High-Level Overview**

  ------------------- ----------------------------------------------------
  **Layer**           **Components**

  **Input**           Twilio SMS Gateway, Phoenix LiveView, iPhone
                      Shortcut API, Raspberry Pi Home Display

  **Processing**      Orchestrator Agent, LLM Intent Parser, Pythonx
                      Whisper Transcription, Privacy Engine

  **Domain Agents**   Calendar, Task, Email, Meal Planner, Family
                      Coordinator, Health & Wellness, Finance, Social,
                      Routines & Habits

  **Cross-Cutting**   LifeAdmin Queue, Briefing Agent, Approval Manager,
                      Weather Service, Learning Engine

  **Integrations**    Google Calendar, Gmail (read-only), Todoist, Asana,
                      Twilio, Weather API

  **Persistence**     SQLite via Ecto, Oban for scheduled jobs
  ------------------- ----------------------------------------------------

**3.2 Supervision Tree**

Each agent is a GenServer managed by the application supervisor. Agents
crash and restart independently.

-   **Application Supervisor**

    -   **Orchestrator** --- Central routing, intent parsing, context
        management

    -   **PrivacyEngine** --- Enforces three-tier data boundaries

    -   **CalendarAgent** --- Google Calendar sync, scheduling, conflict
        detection

    -   **TaskAgent** --- Todoist + Asana integration, delegation
        tracking

    -   **EmailAgent** --- Gmail read-only triage, action item
        extraction

    -   **MealPlannerAgent** --- Meal planning, grocery lists, dietary
        preferences

    -   **FamilyCoordinatorAgent** --- Kids' schedules, school tracking,
        logistics

    -   **HealthAgent** --- Appointments, medications, preventive care
        nudges

    -   **FinanceAgent** --- Bill tracking, subscription monitoring

    -   **SocialAgent** --- Birthdays, RSVPs, gift memory

    -   **RoutinesAgent** --- Family routines and personal habit
        tracking

    -   **WeatherService** --- Forecast caching, weather context for
        other agents

    -   **BriefingAgent** --- Personalized morning briefings per user
        (Oban scheduled)

    -   **ApprovalManager** --- Pending approvals, routing, timeout
        handling

    -   **LifeAdminQueue** --- Cross-agent "things on the radar" tracker

    -   **LearningEngine** --- Preference learning, pattern recognition,
        predictions

    -   **TranscriptionWorker** --- Pythonx + faster-whisper audio
        processing

**3.3 Data Flow**

1.  Input arrives via Twilio SMS, LiveView, or iPhone Shortcut API

2.  If audio, TranscriptionWorker converts speech to text via
    Pythonx/faster-whisper

3.  Orchestrator identifies the user and sends text to LLM for intent
    parsing

4.  LLM returns structured intent (domain, action, entities, confidence)

5.  Orchestrator checks PrivacyEngine for data access boundaries

6.  Orchestrator routes to the appropriate domain agent

7.  Domain agent formulates a proposed action

8.  ApprovalManager sends proposal to the appropriate user via Twilio
    SMS

9.  On approval, agent executes against the external service

10. LearningEngine records the interaction for future pattern analysis

11. Confirmation sent back to the user; LifeAdminQueue updated

**4. Domain Agents**

**4.1 Calendar Agent**

Manages scheduling via Google Calendar REST API. Maintains a local cache
in SQLite for fast conflict detection.

-   **Create/update/delete events** on Google Calendar

-   **Cross-user conflict detection** --- checks both users' schedules
    and family member activities

-   **Smart scheduling** --- suggests optimal times based on existing
    commitments

-   **Recurring event management** --- weekly activities, school
    schedules

-   **Weather-aware** --- queries WeatherService for outdoor event
    awareness

**4.2 Task Agent**

Integrates with Todoist (personal tasks) and Asana (work tasks). Uses
LLM context to route tasks to the right platform. Supports delegation
between household members.

-   **Smart routing** --- LLM determines personal (Todoist) vs. work
    (Asana) based on content

-   **Delegation support** --- assign tasks to the other household
    member with approval

-   **Ownership visibility** --- "Who's handling this?" queries across
    both users

-   **Priority surfacing** --- high-priority items appear in morning
    briefings

-   **Todoist migration** --- existing tasks imported during setup

**4.3 Email Agent**

Read-only Gmail integration via OAuth (gmail.readonly scope). Monitors
both personal and work (Google Workspace) inboxes. Never sends, drafts,
or modifies emails.

**Triage Strategy**

With high email volume (50+/day), the agent classifies emails into
tiers:

-   **Tier 1 --- Immediate SMS:** VIP senders, time-sensitive keywords
    (RSVP, deadline, urgent, canceled), mentions of today/tomorrow

-   **Tier 2 --- Morning briefing:** Important but not urgent --- action
    items, meeting changes, school communications

-   **Tier 3 --- Dashboard only:** Everything else --- newsletters,
    receipts, promotions, FYI threads

-   **Ignored:** Automated notifications, marketing, spam-filtered
    content

**VIP Sender System**

Users configure a VIP sender list during setup and can modify it
anytime. VIP emails are always Tier 1 or 2 regardless of content.
Examples: boss, children's school, spouse, key clients.

**Reply Tracking**

Nora tracks threads where the user's last message is outbound with no
response. After a configurable threshold (default: 3 days), she nudges:
"Still no reply from the contractor about the kitchen quote --- want me
to add a follow-up task?"

**Cost Optimization**

-   **Small/fast LLM for triage** (Haiku-tier), larger model only for
    extraction

-   **Sender classification cache** --- known newsletters skip the LLM
    entirely

-   **Gmail category pre-filter** --- use Google's own labels as a first
    pass

**Privacy**

Email content is always private to the owning user. Extracted data
(bills, action items, calendar events) follows the three-tier model ---
a bill becomes shared, but the email it came from stays private.

**4.4 Meal Planner Agent**

Handles weekly meal planning, grocery list generation, and dietary
preference tracking. Respects specific dietary constraints and learns
from family feedback.

-   **Weekly meal plan generation** --- balanced across dietary needs

-   **Grocery list creation** --- auto-generated from meal plan,
    consolidated across the week

-   **Preference learning** --- tracks thumbs up/down after meals,
    adjusts over time

-   **Dietary constraint management** --- allergies, preferences,
    nutritional goals per family member

-   **Weather-aware suggestions** --- hearty meals on cold days, lighter
    fare in summer

-   **Staples list** --- always-needed items auto-added to grocery runs

**4.5 Family Coordinator Agent**

Tracks family member schedules, activities, and logistics.
Cross-references with Calendar Agent for conflict detection.

-   **Activity tracking** --- school events, sports, appointments per
    family member

-   **Cross-schedule conflict detection** --- alerts when overlapping
    commitments require the same parent

-   **School email parsing** --- newsletters, permission slips, schedule
    changes extracted from Gmail

-   **Permission slip tracking** --- surfaced as tasks with due dates

-   **Snow day / closure monitoring** --- school emails flagged
    immediately via SMS

**4.6 Health & Wellness Agent**

Tracks health-related appointments, medications, and preventive care for
all family members. Data is private by default; appointments show on
shared calendar as "appointment" only.

-   **Preventive care nudges** --- "It's been 11 months since your last
    dentist visit"

-   **Appointment tracking** tied to Calendar Agent

-   **Medication reminders** via SMS at configured times

-   **Prescription refill tracking** --- cycle-based reminders

**4.7 Finance Agent**

Lightweight bill and subscription tracking. Not a full budgeting tool
--- focused on awareness and never missing a due date.

-   **Bill detection from email** --- auto-extracts amount and due date
    from either user's inbox

-   **Subscription monitoring** --- detects recurring charges, flags
    price changes, renewal alerts

-   **Due date reminders** --- surfaced in morning briefing and as
    calendar events

-   **Bills are shared data** --- detected in either inbox, visible to
    both users

**4.8 Social Agent**

Manages the social overhead of a busy family --- birthdays, events,
RSVPs, and gift tracking.

-   **Birthday tracker** with configurable advance reminders

-   **Gift memory** --- tracks past gifts given and received, what was
    well-received

-   **RSVP tracking from email** --- detects invitations, reminds before
    deadlines

-   **Event planning helper** --- "You're hosting dinner for 6 Saturday
    --- here's a suggested menu"

**4.9 Routines & Habits Agent**

Supports both structured family routines and personal habit goals.

**Routines (Family)**

-   **Morning routines:** "Kids' lunches packed? Backpacks ready?"

-   **Evening wind-down:** "Tomorrow's clothes laid out, lunch prep
    done, dishwasher started"

-   **Weekly rhythms:** "Sunday: meal plan. Monday: grocery order."

-   Gentle SMS checklists at the right time

**Habits (Personal, per-user)**

-   **Goal tracking:** Exercise, reading, water intake --- whatever each
    user configures

-   **Light accountability via SMS:** "Did you get that walk in today?
    Reply Y/N"

-   **Weekly summaries:** "You hit your walking goal 3 of the last 4
    weeks"

-   **Smart backoff:** If check-ins are ignored 5x in a row, Nora asks
    whether to pause reminders

**5. Cross-Cutting Systems**

**5.1 LifeAdmin Queue**

A unified "things on the radar" queue that all agents feed into.
Captures obligations that aren't urgent yet but will be --- permission
slips, RSVPs, prescription refills, subscription renewals, birthday gift
shopping.

Each item has: source agent, description, deadline, assigned user (or
unassigned), status, and escalation rules. The LifeAdmin queue is the
core data source for predictive nudges.

-   **Pattern:** Agent detects obligation → calculates when action is
    needed → adds to queue → nudges at the right time → tracks
    completion

**5.2 Weather Service**

A lightweight GenServer that polls a weather API (OpenWeatherMap,
Tomorrow.io, or National Weather Service) once or twice daily and caches
the forecast. Other agents query it for context.

-   **Morning briefing:** Today's forecast included in the daily SMS

-   **Meal planning:** Cold/rainy days get heartier meal suggestions

-   **Scheduling:** Agents aware of outdoor event weather risks

**5.3 Approval Manager**

All agent actions go through the ApprovalManager before execution.
Approvals are routed to the appropriate user via their private Twilio
SMS channel.

+-----------------------------------------------------------------------+
| **Example SMS Approval**                                              |
|                                                                       |
| 📅 I'd like to schedule Jake's dentist:                               |
|                                                                       |
| Dr. Smith, Thu 2:00 PM                                                |
|                                                                       |
| 1️⃣ Approve                                                            |
|                                                                       |
| 2️⃣ Different time                                                     |
|                                                                       |
| 3️⃣ Cancel                                                             |
|                                                                       |
| 4️⃣ Pass to \[partner\]                                                |
|                                                                       |
| Reply 1, 2, 3, or 4                                                   |
+-----------------------------------------------------------------------+

  --------------- --------------------- ------------------------------------
  **State**       **Trigger**           **Behavior**

  **Pending**     Agent proposes action SMS sent to appropriate user.
                                        Expires after configurable timeout
                                        (default: 8 hours).

  **Approved**    User replies "1"      Agent executes against the external
                                        service.

  **Modified**    User replies with     Agent adjusts the proposal and
                  changes               re-sends for approval.

  **Rejected**    User replies "3"      Action cancelled, agent
                                        acknowledges.

  **Delegated**   User replies "4"      Approval re-sent to the other
                                        household member.

  **Expired**     No reply within       Action cancelled, user optionally
                  timeout               notified.
  --------------- --------------------- ------------------------------------

**5.4 Briefing Agent**

Runs as a scheduled Oban job. Each user receives their own personalized
morning briefing at their configured time.

+-----------------------------------------------------------------------+
| **Example Morning Briefing**                                          |
|                                                                       |
| ☀️ Good morning! Here's your Tuesday:                                 |
|                                                                       |
| 🌤️ 62°F, partly cloudy, rain after 4pm                                |
|                                                                       |
| **📅 YOUR DAY**                                                       |
|                                                                       |
| 9:00 Team standup                                                     |
|                                                                       |
| 12:30 Lunch with Sarah                                                |
|                                                                       |
| 3:15 Jake pickup (soccer) --- bring umbrella!                         |
|                                                                       |
| **✅ TOP TASKS**                                                      |
|                                                                       |
| • Submit expense report (Asana, due today)                            |
|                                                                       |
| • Call dentist for Emma (Todoist)                                     |
|                                                                       |
| **📨 EMAIL HIGHLIGHTS**                                               |
|                                                                       |
| • 2 unread from your manager                                          |
|                                                                       |
| • School newsletter: early dismissal Friday                           |
|                                                                       |
| 🍳 DINNER: Lemon herb chicken + roasted veggies                       |
|                                                                       |
| ⚠️ HEADS UP: Emma's recital and Jake's game overlap Thu 4pm           |
+-----------------------------------------------------------------------+

**6. Intelligence & Learning**

Nora gets smarter over time through three learning mechanisms, ranked by
value:

**6.1 Predictive Nudges**

The highest-value intelligence capability. Based on accumulated
knowledge, Nora anticipates needs before the user asks:

-   "School break starts next week --- you haven't booked childcare yet"

-   "You have 5 meetings tomorrow but no lunch blocked --- want me to
    hold 12--1?"

-   "Last year you started holiday shopping mid-November --- want me to
    start a gift list?"

-   "Emma's piano recital is the same week as last year's --- you might
    want to book time off"

**6.2 Preference Learning**

Every interaction is a signal. Nora builds confidence around preferences
per user:

-   Meal preferences: "She always rejects fish on weeknights but likes
    it weekends"

-   Scheduling patterns: "She never books anything before 9am"

-   Approval patterns: "She always approves grocery additions but
    modifies calendar suggestions"

-   Communication style: "She prefers short briefings"

Preferences have a confidence score that increases with consistent
signals and decays if behavior changes.

**6.3 Pattern Recognition**

Nora notices recurring behaviors even if they aren't explicitly
scheduled:

-   "You order takeout every other Friday --- want me to suggest
    places?"

-   "Jake has been picked up late from practice 3 weeks running ---
    shift the calendar event?"

-   "You always add milk mid-week --- want me to auto-add it?"

**6.4 Seasonal & Temporal Awareness**

A simple system aware of seasons, holidays, school calendar, and annual
patterns. "It's September" triggers back-to-school awareness. "It's
early December" triggers holiday prep mode.

**6.5 Learning Aggressiveness**

Nora uses a moderate learning posture: act on medium-confidence
preferences, learn from corrections. Low confidence triggers
clarification; high confidence acts with approval.

**6.6 Transparency & Editability**

Users can view everything Nora has learned about them via the dashboard
--- preferences, patterns, confidence scores. Any learned preference can
be corrected or deleted. This builds trust and catches mistakes.

**6.7 Reasoning Transparency**

Nora explains her reasoning only when it isn't obvious:

-   **No explanation needed:** "Jake has soccer at 3:15 today"

-   **Brief explanation helps:** "Suggesting you block 12--1 tomorrow
    --- you have 5 meetings and no lunch break"

-   **Explanation essential:** "Emma's recital is the same week as last
    year's --- you might want to book time off soon"

**6.8 Technical Implementation**

-   **Preference store:** Key-value table with categories, confidence
    scores, last-updated timestamps. Agents query before suggesting.

-   **Event sourcing light:** Every interaction logged as an event. Oban
    job periodically analyzes for patterns.

-   **LLM-assisted reflection:** Periodically batch recent interactions
    to the LLM: "What patterns do you see?" Cheaper than real-time.

-   **Temporal engine:** Knows about seasons, holidays, school years.
    Triggers contextual awareness.

**7. Input Channels**

**7.1 Twilio SMS**

The primary conversational interface for both users. Each user has their
own SMS thread with Nora via a shared Twilio number (Twilio routes based
on the sender's phone number).

-   **Inbound:** User texts Nora, Twilio webhook hits Phoenix API,
    Orchestrator processes

-   **Outbound:** Briefings, approvals, alerts, habit check-ins --- Nora
    initiates via Twilio API

-   **User identification:** Phone number mapped to user in the database

-   **Rich options:** Numbered reply options for approvals (1/2/3/4)

**7.2 iPhone Action Button Shortcut**

Quick voice input via the iPhone's action button. Audio is recorded and
sent to the server for transcription.

1.  User holds Action Button → Apple Shortcut triggers

2.  Shortcut records audio via native "Record Audio" action

3.  Audio sent as multipart POST to Phoenix API endpoint

4.  TranscriptionWorker uses Pythonx + faster-whisper for transcription

5.  Transcribed text sent to Orchestrator for intent parsing

6.  Response returned to Shortcut --- displayed or spoken aloud

**Transcription Stack**

-   **Runtime:** Pythonx calling Python inline from Elixir

-   **Library:** faster-whisper (CTranslate2-optimized Whisper)

-   **Model:** Configurable --- "base" or "small" depending on hardware

-   **Fallback:** OpenAI Whisper API as backup if local transcription is
    too slow

**7.3 Phoenix LiveView Dashboard**

Real-time web dashboard with authenticated personal and shared views.
Both users log in with individual accounts.

**Dashboard Sections**

-   **Today view:** Calendar, tasks, and family schedule at a glance

-   **Meal planner:** Weekly plan with grocery list, editable inline

-   **Family board:** Each family member's schedule and activities

-   **Approval queue:** Pending actions with
    approve/modify/reject/delegate buttons

-   **LifeAdmin radar:** Upcoming obligations, deadlines, things on the
    horizon

-   **Learned preferences:** View and edit what Nora has learned (per
    user, private)

-   **Habits & routines:** Streaks, completion tracking, routine
    management

-   **History:** Log of all actions, requests, and approvals

**7.4 Family Home Display**

A dedicated always-on display in the kitchen, running on a Raspberry Pi
connected to a TV. Shows only shared, family-level information --- no
private data.

**Hardware**

-   **Raspberry Pi 4 (or Pi Zero 2 W)** running Chromium in kiosk mode

-   **Connected to a TV or monitor** in the kitchen / common area

-   **Boots to full-screen dashboard automatically** --- no login, no
    browser chrome, no cursor

-   **URL:** http://nora.local/dashboard/home

**Display Content**

-   **Today's schedule:** Per-family-member columns showing the day's
    events

-   **Weather:** Current conditions + today's forecast

-   **Tonight's dinner:** From the meal plan

-   **Active task assignments:** "Keith: pick up Jake 3:15 / Mom:
    grocery run after work"

-   **Event countdowns:** "Emma's recital in 3 days"

-   **Family message board:** Nora or either parent can post notes
    visible to everyone

**Behavior**

-   Auto-refreshes via Phoenix PubSub --- updates instantly when agents
    change data

-   Dark mode / clock-only view at night, auto-wakes with the morning
    briefing

-   Designed for glanceability: big text, color coding, no interaction
    required

**8. LLM Integration**

**8.1 Provider-Agnostic Design**

The LLM layer is abstracted behind an Elixir behaviour (LLM.Provider)
allowing provider swaps without touching agent code.

+-----------------------------------------------------------------------+
| **LLM.Provider Behaviour**                                            |
|                                                                       |
| defmodule Nora.LLM.Provider do                                        |
|                                                                       |
| \@callback chat(messages :: list(), opts :: keyword())                |
|                                                                       |
| :: {:ok, response()} \| {:error, term()}                              |
|                                                                       |
| \@callback parse_intent(text :: String.t())                           |
|                                                                       |
| :: {:ok, Intent.t()} \| {:error, term()}                              |
|                                                                       |
| end                                                                   |
+-----------------------------------------------------------------------+

Implementations can target Anthropic (Claude), OpenAI, local models via
Ollama/llama.cpp, or any other provider. Configured via application
config:

+-----------------------------------------------------------------------+
| **Config Example**                                                    |
|                                                                       |
| config :nora, :llm_provider, Nora.LLM.Anthropic                       |
|                                                                       |
| config :nora, :llm_model, \"claude-sonnet-4-20250514\"                |
|                                                                       |
| \# Or for local:                                                      |
|                                                                       |
| config :nora, :llm_provider, Nora.LLM.Ollama                          |
|                                                                       |
| config :nora, :llm_model, \"llama3\"                                  |
+-----------------------------------------------------------------------+

**8.2 Intent Structure**

-   **domain:** calendar \| task \| email \| meal \| family \| health \|
    finance \| social \| routine \| general

-   **action:** create \| update \| delete \| query \| suggest \|
    delegate

-   **entities:** Extracted parameters (date, person, item, location,
    amount, etc.)

-   **confidence:** Float 0.0--1.0; below threshold triggers
    clarification

-   **target_user:** Which user this action pertains to (self, partner,
    shared)

**8.3 Multi-Tier LLM Usage**

To manage costs with high email volume and frequent interactions:

-   **Fast/cheap model (Haiku-tier):** Email triage, simple intent
    classification, sender categorization

-   **Standard model (Sonnet-tier):** Intent parsing, meal suggestions,
    briefing generation, action item extraction

-   **Capable model (Opus-tier):** Complex reasoning, pattern
    reflection, conflict resolution suggestions

**9. External Integrations**

  -------------------- ---------------- ---------------- ------------- -------------
  **Service**          **Purpose**      **Auth**         **Access**    **Privacy**

  **Google Calendar**  Scheduling       OAuth 2.0 (per   Read/Write    Strategic
                                        user)                          

  **Gmail**            Email triage     OAuth 2.0 (per   Read-only     Private
                                        user)                          

  **Todoist**          Personal tasks   API token (per   Read/Write    Private
                                        user)                          

  **Asana**            Work tasks       OAuth 2.0 / PAT  Read/Write    Private

  **Twilio**           SMS in/out       Account SID +    Read/Write    Per-user
                                        token                          

  **Weather API**      Forecast data    API key          Read-only     Shared

  **faster-whisper**   Transcription    Local (Pythonx)  On-demand     Per-user
  -------------------- ---------------- ---------------- ------------- -------------

**10. Data Model**

SQLite via Ecto. All tables include a privacy_tier field
(shared/private/strategic) and a user_id where applicable. External IDs
stored for sync.

**10.1 Core Tables**

-   **users** --- Household members (name, phone, role, preferences,
    briefing_time, dietary_constraints)

-   **events** --- Cached calendar events (user_id, google_id, title,
    start, end, attendees, privacy_tier)

-   **tasks** --- Unified task view (user_id, source, external_id,
    title, priority, due, status, assigned_to, delegated_by)

-   **emails** --- Triage cache (user_id, gmail_id, from, subject, tier,
    action_items, needs_reply, last_reply_at)

-   **meals** --- Meal plans (date, meal_type, recipe, servings, notes,
    rating)

-   **grocery_items** --- Shopping list (meal_id, ingredient, quantity,
    checked, is_staple)

-   **family_members** --- Non-user family (name, relationship, school,
    activities, dietary_constraints)

-   **family_activities** --- Recurring activities (member_id, name,
    schedule, location)

-   **health_records** --- Appointments, medications, refill cycles
    (user_id, private)

-   **bills** --- Detected bills (detected_in_user_id, payee, amount,
    due_date, status, privacy_tier: shared)

-   **subscriptions** --- Recurring charges (service, amount, frequency,
    last_charged, next_renewal)

-   **contacts** --- Important people (name, relationship, birthday,
    dietary_prefs, gift_history)

-   **rsvps** --- Pending invitations (event, source_email_id, deadline,
    status)

-   **routines** --- Family routines (name, schedule, checklist_items,
    assigned_users)

-   **habits** --- Personal habits (user_id, name, goal_frequency,
    current_streak, history)

-   **approvals** --- Approval records (agent, action_type, payload,
    status, user_id, delegated_to, responded_at)

-   **preferences** --- Learned preferences (user_id, category, key,
    value, confidence, updated_at)

-   **life_admin_items** --- LifeAdmin queue (source_agent, description,
    deadline, assigned_user, status, escalation)

-   **conversations** --- Message history (user_id, channel, direction,
    content, intent, timestamp)

-   **messages** --- Family message board (user_id, content, posted_at,
    expires_at)

**11. Personality & Tone**

Nora has a consistent personality: warm, efficient, and slightly witty.
She feels like a trusted, organized friend who happens to have perfect
memory and infinite patience.

**11.1 Tone Guidelines**

-   **Warm:** Uses friendly language, occasionally uses emoji in SMS,
    acknowledges feelings

-   **Efficient:** Gets to the point. Doesn't over-explain. Respects the
    user's time.

-   **Slightly witty:** Light humor when appropriate, never sarcastic or
    annoying. A well-timed observation, not constant jokes.

-   **Supportive, not nagging:** Nudges gently. Backs off when ignored.
    Never guilt-trips.

**11.2 Configurability**

For open source distribution, the personality is defined in a
configuration file:

+-----------------------------------------------------------------------+
| **Personality Config**                                                |
|                                                                       |
| config :nora, :assistant_name, \"Nora\"                               |
|                                                                       |
| config :nora, :personality, %{                                        |
|                                                                       |
| tone: :warm,                                                          |
|                                                                       |
| humor: :light,                                                        |
|                                                                       |
| verbosity: :concise,                                                  |
|                                                                       |
| emoji_usage: :moderate,                                               |
|                                                                       |
| system_prompt: \"You are Nora, a warm and efficient\...\"             |
|                                                                       |
| }                                                                     |
+-----------------------------------------------------------------------+

**12. Technology Stack**

  --------------------- ------------------------ -------------------------
  **Component**         **Technology**           **Notes**

  **Language**          Elixir 1.20.0-rc.2-otp-28  OTP 28.4

  **Web Framework**     Phoenix 1.8+ / LiveView  Dashboard + home
                        1.1+                     display + API

  **Database**          SQLite via Ecto          ecto_sqlite3 adapter

  **Background Jobs**   Oban                     Briefings, email polling,
                                                 learning

  **Python Interop**    Pythonx                  Inline Python from Elixir

  **Transcription**     faster-whisper           CTranslate2-optimized
                                                 Whisper

  **LLM**               Provider-agnostic        Anthropic, OpenAI, or
                                                 local

  **SMS**               Twilio                   Shared number, per-user
                                                 routing

  **HTTP Client**       Req                      All API integrations

  **Home Display**      Raspberry Pi + Chromium  LiveView endpoint,
                        kiosk                    always-on

  **Testing**           ExUnit + Mox             Mock external services
  --------------------- ------------------------ -------------------------

**13. Build Plan**

Five progressive layers, each delivering usable functionality.

**Layer 1: Foundation**

*Minimum viable assistant. Text in, smart response out.*

-   Phoenix project with SQLite, Ecto schemas, multi-user auth

-   API endpoint for iPhone Shortcut (text input first)

-   Orchestrator GenServer with LLM intent parsing

-   Twilio SMS integration (both users registered)

-   Basic conversational responses (no agent actions yet)

-   Configurable assistant name

**Layer 2: Core Agents + Approvals**

*Nora can take real actions with human approval.*

-   Calendar Agent with Google Calendar integration

-   Task Agent with Todoist + Asana integration

-   ApprovalManager with SMS approval flow (including delegation)

-   Task delegation between users

-   Privacy Engine (three-tier model)

-   Basic conflict detection

**Layer 3: Email + Family + Meals**

*Nora becomes proactive and household-aware.*

-   Email Agent with Gmail read-only integration (both accounts)

-   VIP sender system and email triage

-   Family Coordinator Agent with school email parsing

-   Meal Planner Agent with dietary preferences

-   Personalized morning briefings via Oban

-   Grocery list generation

-   LifeAdmin Queue

**Layer 4: Life Management**

*Health, finances, social, and routines round out Nora's capabilities.*

-   Health & Wellness Agent (preventive care, medications)

-   Finance Agent (bill detection, subscription monitoring)

-   Social Agent (birthdays, RSVPs, gift memory)

-   Routines & Habits Agent

-   Weather Service integration

-   Phoenix LiveView dashboard (full version, both views)

**Layer 5: Intelligence + Home Display**

*Nora gets smarter and gets a physical presence in the home.*

-   Pythonx + faster-whisper audio transcription

-   iPhone Shortcut updated to send audio

-   Learning Engine (preferences, patterns, predictions)

-   Transparent/editable preferences on dashboard

-   Predictive nudges

-   Raspberry Pi home display (LiveView kiosk mode)

-   Seasonal/temporal awareness

-   Smart grocery list with staples + preference learning

**14. Open Questions & Decisions**

  -------- ------------------------------- ------------------------------------
  **\#**   **Question**                    **Notes**

  1        Hosting environment             VPS, home server, or cloud? Affects
                                           transcription model size and email
                                           polling frequency.

  2        Dietary constraints details     Gather specific allergies,
                                           preferences, and per-family-member
                                           needs.

  3        Whisper model size              tiny/base/small --- depends on
                                           hosting hardware and accuracy needs.

  4        Morning briefing times          Configurable per user. What are the
                                           defaults?

  5        Approval timeout                How long before pending approvals
                                           expire? Resolved: 8 hours.

  6        Email polling frequency         Every 2 min? 5 min? Gmail push
                                           notifications via Pub/Sub as
                                           alternative?

  7        VIP sender initial list         Gather from both users during setup
                                           wizard.

  8        Reply tracking threshold        Default 3 days before nudging about
                                           unanswered emails.

  9        Habit backoff threshold         Resolved: pause reminders after 5
                                           consecutive ignores.

  10       Relationship graph / personal   Deferred to post-v1. Revisit after
           CRM                             core agents are stable.

  11       Open source license             MIT? Apache 2.0? AGPL?

  12       Setup wizard scope              What does first-run onboarding
                                           collect? Name, API keys, phone,
                                           VIPs, dietary, briefing time.
  -------- ------------------------------- ------------------------------------

*End of Design Specification --- Nora v2.0*
