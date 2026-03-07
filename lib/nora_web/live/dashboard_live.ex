defmodule NoraWeb.DashboardLive do
  @moduledoc """
  Main authenticated dashboard for household members.

  Provides a tabbed interface with:
  - **Today** — Calendar events, tasks, family schedule, and end-of-day recap
  - **Chat** — Conversation history with the assistant via the Orchestrator
  - **Approvals** — Pending actions with approve/reject/delegate buttons
  - **History** — Log of all actions and approvals with filtering

  Subscribes to PubSub topics for real-time updates across all tabs.
  """

  use NoraWeb, :live_view

  alias Nora.Approval
  alias Nora.Approval.Approval, as: ApprovalSchema
  alias Nora.Calendar
  alias Nora.Config
  alias Nora.Conversations
  alias Nora.Family
  alias Nora.Finance
  alias Nora.Health
  alias Nora.Home
  alias Nora.LifeAdmin
  alias Nora.Meals
  alias Nora.Orchestrator.Orchestrator
  alias Nora.Preferences
  alias Nora.Repo
  alias Nora.Routines
  alias Nora.Social
  alias Nora.Tasks

  on_mount {NoraWeb.UserAuth, :ensure_authenticated}

  @valid_tabs ~w(today chat meals family life_admin approvals history health finance social habits preferences)

  # ── Lifecycle ────────────────────────────────────────────────

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user

    if connected?(socket) do
      Phoenix.PubSub.subscribe(Nora.PubSub, "approvals:#{user.id}")
      Phoenix.PubSub.subscribe(Nora.PubSub, "calendar:#{user.id}")
      Phoenix.PubSub.subscribe(Nora.PubSub, "tasks:#{user.id}")
      Phoenix.PubSub.subscribe(Nora.PubSub, "household:shared")
      Phoenix.PubSub.subscribe(Nora.PubSub, "home_display")
    end

    conversations = Conversations.list_conversations_for_user(user.id)

    socket =
      socket
      |> assign(:assistant_name, Config.assistant_name())
      |> assign(:orchestrator, Orchestrator)
      |> assign(:sending, false)
      |> assign(:active_tab, "today")
      |> assign(:history_filter, %{agent: "", status: ""})
      |> assign(:editing_meal_id, nil)
      |> assign(:editing_pref_id, nil)
      |> assign(:message_form, to_form(Home.change_message(%Home.Message{}, %{}), as: :message))
      |> stream(:conversations, conversations)
      |> load_tab_data("today", user)

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    tab = normalize_tab(params["tab"])
    user = socket.assigns.current_scope.user

    socket =
      socket
      |> assign(:active_tab, tab)
      |> load_tab_data(tab, user)

    {:noreply, socket}
  end

  # ── Events ───────────────────────────────────────────────────

  @impl true
  def handle_event("send_message", %{"message" => message}, socket) when message != "" do
    user = socket.assigns.current_scope.user
    orchestrator = socket.assigns.orchestrator

    {:ok, response} = Orchestrator.process_message(orchestrator, user.id, message, :web)

    {:ok, inbound} =
      Conversations.create_conversation(%{
        user_id: user.id,
        channel: :web,
        direction: :inbound,
        content: message,
        intent: serialize_intent(response.intent)
      })

    {:ok, outbound} =
      Conversations.create_conversation(%{
        user_id: user.id,
        channel: :web,
        direction: :outbound,
        content: response.text
      })

    socket =
      socket
      |> stream_insert(:conversations, inbound)
      |> stream_insert(:conversations, outbound)

    {:noreply, socket}
  end

  def handle_event("send_message", _params, socket), do: {:noreply, socket}

  def handle_event("approve", %{"id" => id}, socket) do
    handle_approval_action(socket, String.to_integer(id), :approved)
  end

  def handle_event("reject", %{"id" => id}, socket) do
    handle_approval_action(socket, String.to_integer(id), :rejected)
  end

  def handle_event("delegate", %{"id" => id}, socket) do
    handle_approval_action(socket, String.to_integer(id), :delegated)
  end

  def handle_event("toggle_grocery", %{"id" => id}, socket) do
    item = Meals.get_grocery_item(String.to_integer(id))

    if item do
      {:ok, _updated} = Meals.update_grocery_item(item, %{checked: !item.checked})
      grocery_items = Meals.list_grocery_items()
      {:noreply, assign(socket, :grocery_items, grocery_items)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("edit_meal", %{"id" => id}, socket) do
    meal_id = String.to_integer(id)
    meal = Meals.get_meal(meal_id)

    if meal do
      form = meal |> Meals.Meal.changeset(%{}) |> to_form(as: :meal)

      socket =
        socket
        |> assign(:editing_meal_id, meal_id)
        |> assign(:meal_form, form)

      {:noreply, socket}
    else
      {:noreply, socket}
    end
  end

  def handle_event("cancel_edit_meal", _params, socket) do
    {:noreply, assign(socket, :editing_meal_id, nil)}
  end

  def handle_event("save_meal", %{"meal" => meal_params}, socket) do
    meal_id = socket.assigns.editing_meal_id
    meal = Meals.get_meal(meal_id)

    if meal do
      {:ok, _updated} = Meals.update_meal(meal, meal_params)
      user = socket.assigns.current_scope.user

      socket =
        socket
        |> assign(:editing_meal_id, nil)
        |> load_tab_data("meals", user)

      {:noreply, socket}
    else
      {:noreply, socket}
    end
  end

  def handle_event("complete_item", %{"id" => id}, socket) do
    item = LifeAdmin.get_item(String.to_integer(id))

    if item do
      {:ok, _updated} = LifeAdmin.complete_item(item)
      user = socket.assigns.current_scope.user
      {:noreply, load_tab_data(socket, "life_admin", user)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("filter_history", %{"filter" => filter_params}, socket) do
    user = socket.assigns.current_scope.user
    filter = %{agent: filter_params["agent"] || "", status: filter_params["status"] || ""}

    opts =
      []
      |> maybe_add_filter(:agent, filter.agent)
      |> maybe_add_filter(:status, filter.status)

    history = Approval.list_approvals(user.id, opts)

    socket =
      socket
      |> assign(:history_filter, filter)
      |> assign(:history, history)

    {:noreply, socket}
  end

  def handle_event("edit_pref", %{"id" => id}, socket) do
    user = socket.assigns.current_scope.user
    pref = Preferences.get_preference(String.to_integer(id))

    if pref && pref.user_id == user.id do
      form = pref |> Preferences.change_preference(%{}) |> to_form(as: :preference)

      socket =
        socket
        |> assign(:editing_pref_id, pref.id)
        |> assign(:pref_form, form)

      {:noreply, socket}
    else
      {:noreply, socket}
    end
  end

  def handle_event("cancel_edit_pref", _params, socket) do
    {:noreply, assign(socket, :editing_pref_id, nil)}
  end

  def handle_event("save_pref", %{"preference" => pref_params}, socket) do
    user = socket.assigns.current_scope.user
    pref_id = socket.assigns.editing_pref_id
    pref = Preferences.get_preference(pref_id)

    if pref && pref.user_id == user.id do
      {:ok, _updated} = Preferences.update_preference(pref, pref_params)

      socket =
        socket
        |> assign(:editing_pref_id, nil)
        |> load_tab_data("preferences", user)

      {:noreply, socket}
    else
      {:noreply, socket}
    end
  end

  def handle_event("post_home_message", %{"message" => message_params}, socket) do
    user = socket.assigns.current_scope.user

    attrs =
      message_params
      |> Map.put("user_id", user.id)
      |> Map.put("posted_at", DateTime.utc_now())

    case Home.create_message(attrs) do
      {:ok, _message} ->
        socket =
          socket
          |> assign(
            :message_form,
            to_form(Home.change_message(%Home.Message{}, %{}), as: :message)
          )
          |> assign(:home_messages, Home.list_active_messages())

        {:noreply, socket}

      {:error, changeset} ->
        {:noreply, assign(socket, :message_form, to_form(changeset, as: :message))}
    end
  end

  def handle_event("delete_pref", %{"id" => id}, socket) do
    user = socket.assigns.current_scope.user
    pref = Preferences.get_preference(String.to_integer(id))

    if pref && pref.user_id == user.id do
      if pref.source in ["learned", "pattern"] do
        {:ok, _} = Preferences.soft_delete_preference(pref)
      else
        {:ok, _} = Preferences.delete_preference(pref)
      end

      {:noreply, load_tab_data(socket, "preferences", user)}
    else
      {:noreply, socket}
    end
  end

  # ── PubSub Info ──────────────────────────────────────────────

  @impl true
  def handle_info({:set_orchestrator, name}, socket) do
    {:noreply, assign(socket, :orchestrator, name)}
  end

  def handle_info({:approval_created, _approval}, socket) do
    user = socket.assigns.current_scope.user
    {:noreply, reload_approvals(socket, user)}
  end

  def handle_info({:approval_updated, _approval}, socket) do
    user = socket.assigns.current_scope.user
    {:noreply, reload_approvals(socket, user)}
  end

  def handle_info({:calendar_updated, _event}, socket) do
    user = socket.assigns.current_scope.user
    {:noreply, load_tab_data(socket, "today", user)}
  end

  def handle_info({:tasks_updated, _task}, socket) do
    user = socket.assigns.current_scope.user
    {:noreply, load_tab_data(socket, "today", user)}
  end

  def handle_info({event, _data}, socket)
      when event in [:meal_updated, :meal_created, :grocery_updated] do
    user = socket.assigns.current_scope.user
    {:noreply, load_tab_data(socket, "meals", user)}
  end

  def handle_info({event, _data}, socket)
      when event in [:member_updated, :member_created, :activity_updated] do
    user = socket.assigns.current_scope.user
    {:noreply, load_tab_data(socket, "family", user)}
  end

  def handle_info({event, _data}, socket)
      when event in [:item_created, :item_updated, :item_completed] do
    user = socket.assigns.current_scope.user
    {:noreply, load_tab_data(socket, "life_admin", user)}
  end

  def handle_info({:message_posted, _message}, socket) do
    {:noreply, assign(socket, :home_messages, Home.list_active_messages())}
  end

  def handle_info(_msg, socket), do: {:noreply, socket}

  # ── Private ──────────────────────────────────────────────────

  defp normalize_tab(tab) when tab in @valid_tabs, do: tab
  defp normalize_tab(_), do: "today"

  defp load_tab_data(socket, "today", user) do
    today = Date.utc_today()
    {start_dt, end_dt} = day_range(today)
    tomorrow = Date.add(today, 1)
    {tomorrow_start, tomorrow_end} = day_range(tomorrow)
    day_of_week = today |> Date.day_of_week() |> day_name()

    events = Calendar.list_events(user.id, start_dt, end_dt)
    tasks = Tasks.due_today_urgent(user.id, today)
    family_activities = Family.list_activities_for_day(day_of_week)
    tomorrow_events = Calendar.list_events(user.id, tomorrow_start, tomorrow_end)

    socket
    |> assign(:today_events, events)
    |> assign(:today_tasks, tasks)
    |> assign(:family_activities, family_activities)
    |> assign(:tomorrow_events, tomorrow_events)
    |> assign(:home_messages, Home.list_active_messages())
  end

  defp load_tab_data(socket, "approvals", user) do
    pending = Approval.pending_for_user(user.id)
    assign(socket, :pending_approvals, pending)
  end

  defp load_tab_data(socket, "history", user) do
    filter = socket.assigns[:history_filter] || %{agent: "", status: ""}

    opts =
      []
      |> maybe_add_filter(:agent, filter.agent)
      |> maybe_add_filter(:status, filter.status)

    history = Approval.list_approvals(user.id, opts)
    assign(socket, :history, history)
  end

  defp load_tab_data(socket, "meals", _user) do
    today = Date.utc_today()
    start_of_week = Date.beginning_of_week(today, :monday)
    weekly_meals = Meals.list_meals_for_week(start_of_week)
    grocery_items = Meals.list_grocery_items()

    socket
    |> assign(:weekly_meals, weekly_meals)
    |> assign(:grocery_items, grocery_items)
    |> assign(:week_start, start_of_week)
  end

  defp load_tab_data(socket, "family", _user) do
    members = Family.list_all_members()

    members_with_activities =
      Enum.map(members, fn m ->
        activities = Family.list_activities(m.id)
        Map.put(m, :activities, activities)
      end)

    assign(socket, :family_members, members_with_activities)
  end

  defp load_tab_data(socket, "life_admin", _user) do
    items = LifeAdmin.list_active_items()
    assign(socket, :life_admin_items, items)
  end

  defp load_tab_data(socket, "health", user) do
    records = Health.list_records(user.id)
    assign(socket, :health_records, records)
  end

  defp load_tab_data(socket, "finance", _user) do
    bills = Finance.list_bills()
    subscriptions = Finance.list_subscriptions()

    socket
    |> assign(:bills, bills)
    |> assign(:subscriptions, subscriptions)
  end

  defp load_tab_data(socket, "social", _user) do
    contacts = Social.list_contacts() |> Nora.Repo.preload(:gifts)
    rsvps = Social.list_rsvps()

    socket
    |> assign(:contacts, contacts)
    |> assign(:rsvps, rsvps)
  end

  defp load_tab_data(socket, "habits", user) do
    habits = Routines.list_habits_for_user(user.id)
    assign(socket, :habits, habits)
  end

  defp load_tab_data(socket, "preferences", user) do
    preferences = Preferences.list_preferences(user.id)
    assign(socket, :preferences, preferences)
  end

  defp load_tab_data(socket, _tab, _user), do: socket

  defp reload_approvals(socket, user) do
    pending = Approval.pending_for_user(user.id)
    assign(socket, :pending_approvals, pending)
  end

  defp handle_approval_action(socket, approval_id, new_status) do
    user = socket.assigns.current_scope.user
    user_id = user.id

    case Repo.get(ApprovalSchema, approval_id) do
      %ApprovalSchema{user_id: ^user_id, status: :pending} = approval ->
        attrs = build_approval_attrs(new_status, user.id)

        {:ok, _updated} =
          approval
          |> ApprovalSchema.changeset(attrs)
          |> Repo.update()

        pending = Approval.pending_for_user(user.id)
        {:noreply, assign(socket, :pending_approvals, pending)}

      _ ->
        {:noreply, put_flash(socket, :error, "Approval not found or not yours")}
    end
  end

  defp build_approval_attrs(:delegated, user_id) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    attrs = %{status: :delegated, responded_at: now}
    delegate = find_delegate(user_id)
    if delegate, do: Map.put(attrs, :delegated_to, delegate.id), else: attrs
  end

  defp build_approval_attrs(status, _user_id) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    %{status: status, responded_at: now}
  end

  defp find_delegate(user_id) do
    Nora.Accounts.list_household_users()
    |> Enum.reject(fn u -> u.id == user_id end)
    |> List.first()
  end

  defp maybe_add_filter(opts, _key, ""), do: opts
  defp maybe_add_filter(opts, _key, nil), do: opts

  defp maybe_add_filter(opts, :status, value) do
    Keyword.put(opts, :status, String.to_existing_atom(value))
  end

  defp maybe_add_filter(opts, key, value), do: Keyword.put(opts, key, value)

  defp serialize_intent(nil), do: nil

  defp serialize_intent(intent) do
    %{
      domain: intent.domain,
      action: intent.action,
      entities: intent.entities,
      confidence: intent.confidence
    }
  end

  defp day_range(date) do
    start_dt = DateTime.new!(date, ~T[00:00:00], "Etc/UTC")
    end_dt = DateTime.new!(Date.add(date, 1), ~T[00:00:00], "Etc/UTC")
    {start_dt, end_dt}
  end

  defp day_name(1), do: "monday"
  defp day_name(2), do: "tuesday"
  defp day_name(3), do: "wednesday"
  defp day_name(4), do: "thursday"
  defp day_name(5), do: "friday"
  defp day_name(6), do: "saturday"
  defp day_name(7), do: "sunday"

  defp format_time(%DateTime{} = dt) do
    Elixir.Calendar.strftime(dt, "%H:%M")
  end

  defp format_time(%Time{} = t) do
    Elixir.Calendar.strftime(t, "%H:%M")
  end

  defp format_time(_), do: ""

  defp format_datetime(%DateTime{} = dt) do
    Elixir.Calendar.strftime(dt, "%b %d, %H:%M")
  end

  defp format_datetime(_), do: ""

  defp status_badge_class(status) do
    case status do
      :pending -> "badge-warning"
      :approved -> "badge-success"
      :rejected -> "badge-error"
      :modified -> "badge-info"
      :delegated -> "badge-secondary"
      :expired -> "badge-ghost"
      _ -> "badge-ghost"
    end
  end

  defp source_badge_class(source) do
    case source do
      "explicit" -> "badge-primary"
      "learned" -> "badge-info"
      "pattern" -> "badge-secondary"
      _ -> "badge-ghost"
    end
  end

  @nav_items [
    %{id: "nav-today", label: "Today", icon: "hero-calendar-days", tab: "today"},
    %{id: "nav-chat", label: "Chat", icon: "hero-chat-bubble-left-right", tab: "chat"},
    %{id: "nav-meals", label: "Meals", icon: "hero-cake", tab: "meals"},
    %{id: "nav-family", label: "Family", icon: "hero-user-group", tab: "family"},
    %{
      id: "nav-life-admin",
      label: "LifeAdmin",
      icon: "hero-clipboard-document-check",
      tab: "life_admin"
    },
    %{id: "nav-health", label: "Health", icon: "hero-heart", tab: "health"},
    %{id: "nav-finance", label: "Finance", icon: "hero-banknotes", tab: "finance"},
    %{id: "nav-social", label: "Social", icon: "hero-globe-alt", tab: "social"},
    %{id: "nav-habits", label: "Habits", icon: "hero-fire", tab: "habits"},
    %{id: "nav-approvals", label: "Approvals", icon: "hero-check-circle", tab: "approvals"},
    %{id: "nav-history", label: "History", icon: "hero-clock", tab: "history"},
    %{id: "nav-preferences", label: "Preferences", icon: "hero-cog-6-tooth", tab: "preferences"}
  ]

  # ── Render ───────────────────────────────────────────────────

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :nav_items, @nav_items)

    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="flex flex-col h-[calc(100vh-8rem)]">
        <%!-- Header --%>
        <div class="flex items-center justify-between mb-4">
          <h1 class="text-2xl font-bold">{@assistant_name}</h1>
        </div>

        <%!-- Navigation tabs --%>
        <nav class="flex gap-1 mb-4 overflow-x-auto pb-2">
          <.link
            :for={item <- @nav_items}
            id={item.id}
            patch={~p"/dashboard?tab=#{item.tab}"}
            class={[
              "btn btn-sm whitespace-nowrap",
              if(@active_tab == item.tab, do: "btn-primary", else: "btn-ghost")
            ]}
          >
            <.icon name={item.icon} class="size-4" />
            <span class="hidden sm:inline">{item.label}</span>
          </.link>
        </nav>

        <%!-- Tab content --%>
        <div class="flex-1 overflow-y-auto">
          {render_tab(assigns)}
        </div>
      </div>
    </Layouts.app>
    """
  end

  # ── Tab Renderers ────────────────────────────────────────────

  defp render_tab(%{active_tab: "today"} = assigns) do
    ~H"""
    <div id="today-view" class="space-y-6">
      <%!-- Calendar Events --%>
      <section id="today-events">
        <h2 class="text-lg font-semibold mb-3 flex items-center gap-2">
          <.icon name="hero-calendar-days" class="size-5" /> Today's Events
        </h2>
        <%= if @today_events == [] do %>
          <p class="text-base-content/50 text-sm">No events scheduled for today.</p>
        <% else %>
          <div class="space-y-2">
            <div
              :for={event <- @today_events}
              id={"event-#{event.id}"}
              class="card card-border bg-base-100 p-3"
            >
              <div class="flex items-center justify-between">
                <span class="font-medium">{event.title}</span>
                <span class="text-sm text-base-content/60">
                  {format_time(event.start_time)} - {format_time(event.end_time)}
                </span>
              </div>
              <p :if={event.location} class="text-sm text-base-content/60 mt-1">
                <.icon name="hero-map-pin" class="size-3 inline" /> {event.location}
              </p>
            </div>
          </div>
        <% end %>
      </section>

      <%!-- Tasks Due Today --%>
      <section id="today-tasks">
        <h2 class="text-lg font-semibold mb-3 flex items-center gap-2">
          <.icon name="hero-clipboard-document-list" class="size-5" /> Tasks Due Today
        </h2>
        <%= if @today_tasks == [] do %>
          <p class="text-base-content/50 text-sm">No urgent tasks due today.</p>
        <% else %>
          <div class="space-y-2">
            <div
              :for={task <- @today_tasks}
              id={"task-#{task.id}"}
              class="card card-border bg-base-100 p-3 flex flex-row items-center gap-3"
            >
              <div class={[
                "badge badge-sm",
                if(task.priority <= 1, do: "badge-error", else: "badge-warning")
              ]}>
                P{task.priority}
              </div>
              <span class="font-medium flex-1">{task.title}</span>
              <span class="badge badge-sm badge-ghost">{task.status}</span>
            </div>
          </div>
        <% end %>
      </section>

      <%!-- Family Schedule --%>
      <section id="today-family">
        <h2 class="text-lg font-semibold mb-3 flex items-center gap-2">
          <.icon name="hero-user-group" class="size-5" /> Family Schedule
        </h2>
        <%= if @family_activities == [] do %>
          <p class="text-base-content/50 text-sm">No family activities scheduled for today.</p>
        <% else %>
          <div class="space-y-2">
            <div
              :for={activity <- @family_activities}
              id={"activity-#{activity.id}"}
              class="card card-border bg-base-100 p-3"
            >
              <div class="flex items-center justify-between">
                <div>
                  <span class="font-medium">{activity.name}</span>
                  <span :if={activity.member} class="text-sm text-base-content/60 ml-2">
                    ({activity.member.name})
                  </span>
                </div>
                <span class="text-sm text-base-content/60">
                  {format_time(activity.start_time)} - {format_time(activity.end_time)}
                </span>
              </div>
              <p :if={activity.location} class="text-sm text-base-content/60 mt-1">
                <.icon name="hero-map-pin" class="size-3 inline" /> {activity.location}
              </p>
            </div>
          </div>
        <% end %>
      </section>

      <%!-- Home Message Board --%>
      <section id="home-message-board">
        <h2 class="text-lg font-semibold mb-3 flex items-center gap-2">
          <.icon name="hero-chat-bubble-left-right" class="size-5" /> Home Message Board
        </h2>
        <.form
          for={@message_form}
          id="home-message-form"
          phx-submit="post_home_message"
          class="flex gap-2 mb-3"
        >
          <.input
            field={@message_form[:content]}
            type="text"
            placeholder="Post a note to the home display..."
            class="input input-bordered flex-1"
          />
          <button type="submit" class="btn btn-primary btn-sm">Post</button>
        </.form>
        <%= if @home_messages == [] do %>
          <p class="text-base-content/50 text-sm">No messages on the board.</p>
        <% else %>
          <div class="space-y-2">
            <div
              :for={msg <- @home_messages}
              id={"home-msg-#{msg.id}"}
              class="card card-border bg-base-100 p-3"
            >
              <p>{msg.content}</p>
              <p class="text-xs text-base-content/50 mt-1">
                <%= if msg.user do %>
                  {msg.user.email |> String.split("@") |> hd()}
                <% else %>
                  {Nora.Config.assistant_name()}
                <% end %>
              </p>
            </div>
          </div>
        <% end %>
      </section>

      <%!-- End-of-Day Recap --%>
      <section id="end-of-day-recap" class="mt-6 p-4 bg-base-200 rounded-box">
        <h2 class="text-lg font-semibold mb-3 flex items-center gap-2">
          <.icon name="hero-arrow-right" class="size-5" /> Tomorrow Preview
        </h2>
        <%= if @tomorrow_events == [] do %>
          <p class="text-base-content/50 text-sm">Nothing scheduled for tomorrow yet.</p>
        <% else %>
          <div class="space-y-2">
            <div :for={event <- @tomorrow_events} class="flex items-center justify-between text-sm">
              <span>{event.title}</span>
              <span class="text-base-content/60">
                {format_time(event.start_time)} - {format_time(event.end_time)}
              </span>
            </div>
          </div>
        <% end %>
      </section>
    </div>
    """
  end

  defp render_tab(%{active_tab: "chat"} = assigns) do
    ~H"""
    <div id="chat-view" class="flex flex-col h-full">
      <%!-- Conversation area --%>
      <div
        id="conversations"
        phx-update="stream"
        class="flex-1 overflow-y-auto space-y-3 p-4 bg-base-200 rounded-box mb-4"
      >
        <div id="conversations-empty" class="hidden only:block text-center text-base-content/50 py-8">
          No conversations yet. Send a message to get started!
        </div>
        <div
          :for={{dom_id, conversation} <- @streams.conversations}
          id={dom_id}
          class={[
            "chat",
            if(conversation.direction == :inbound, do: "chat-end", else: "chat-start")
          ]}
        >
          <div class={[
            "chat-bubble",
            if(conversation.direction == :inbound,
              do: "chat-bubble-primary",
              else: "chat-bubble-neutral"
            )
          ]}>
            {conversation.content}
          </div>
        </div>
      </div>

      <%!-- Message input form --%>
      <.form for={%{}} id="message-form" phx-submit="send_message" class="flex gap-2">
        <input
          type="text"
          name="message"
          id="message-input"
          placeholder={"Message #{@assistant_name}..."}
          class="input input-bordered flex-1"
          autocomplete="off"
        />
        <button type="submit" class="btn btn-primary">
          <.icon name="hero-paper-airplane" class="size-5" />
          <span class="hidden sm:inline">Send</span>
        </button>
      </.form>
    </div>
    """
  end

  defp render_tab(%{active_tab: "approvals"} = assigns) do
    ~H"""
    <div id="approvals-view" class="space-y-4">
      <h2 class="text-lg font-semibold flex items-center gap-2">
        <.icon name="hero-check-circle" class="size-5" /> Pending Approvals
      </h2>
      <%= if @pending_approvals == [] do %>
        <p class="text-base-content/50 text-sm">No pending approvals. You're all caught up!</p>
      <% else %>
        <div class="space-y-3">
          <div
            :for={approval <- @pending_approvals}
            id={"approval-#{approval.id}"}
            class="card card-border bg-base-100 p-4"
          >
            <div class="flex items-start justify-between mb-2">
              <div>
                <span class="badge badge-sm badge-outline">{approval.agent}</span>
                <span class="font-medium ml-2">{approval.action_type}</span>
              </div>
              <span class="text-xs text-base-content/50">
                {format_datetime(approval.inserted_at)}
              </span>
            </div>
            <div class="text-sm text-base-content/70 mb-3">
              {format_approval_payload(approval.payload)}
            </div>
            <div class="flex gap-2">
              <button
                id={"approve-btn-#{approval.id}"}
                phx-click="approve"
                phx-value-id={approval.id}
                class="btn btn-success btn-sm"
              >
                <.icon name="hero-check" class="size-4" /> Approve
              </button>
              <button
                id={"reject-btn-#{approval.id}"}
                phx-click="reject"
                phx-value-id={approval.id}
                class="btn btn-error btn-sm"
              >
                <.icon name="hero-x-mark" class="size-4" /> Reject
              </button>
              <button
                id={"delegate-btn-#{approval.id}"}
                phx-click="delegate"
                phx-value-id={approval.id}
                class="btn btn-ghost btn-sm"
              >
                <.icon name="hero-arrow-right" class="size-4" /> Delegate
              </button>
            </div>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  defp render_tab(%{active_tab: "history"} = assigns) do
    ~H"""
    <div id="history-view" class="space-y-4">
      <h2 class="text-lg font-semibold flex items-center gap-2">
        <.icon name="hero-clock" class="size-5" /> History
      </h2>

      <%!-- Filters --%>
      <.form
        for={%{}}
        id="history-filter-form"
        phx-change="filter_history"
        class="flex gap-3 flex-wrap"
      >
        <select name="filter[agent]" class="select select-bordered select-sm">
          <option value="">All agents</option>
          <option value="calendar" selected={@history_filter.agent == "calendar"}>Calendar</option>
          <option value="tasks" selected={@history_filter.agent == "tasks"}>Tasks</option>
          <option value="email" selected={@history_filter.agent == "email"}>Email</option>
          <option value="family" selected={@history_filter.agent == "family"}>Family</option>
          <option value="meals" selected={@history_filter.agent == "meals"}>Meals</option>
          <option value="health" selected={@history_filter.agent == "health"}>Health</option>
          <option value="finance" selected={@history_filter.agent == "finance"}>Finance</option>
          <option value="social" selected={@history_filter.agent == "social"}>Social</option>
          <option value="routines" selected={@history_filter.agent == "routines"}>Routines</option>
        </select>
        <select name="filter[status]" class="select select-bordered select-sm">
          <option value="">All statuses</option>
          <option value="pending" selected={@history_filter.status == "pending"}>Pending</option>
          <option value="approved" selected={@history_filter.status == "approved"}>Approved</option>
          <option value="rejected" selected={@history_filter.status == "rejected"}>Rejected</option>
          <option value="modified" selected={@history_filter.status == "modified"}>Modified</option>
          <option value="delegated" selected={@history_filter.status == "delegated"}>
            Delegated
          </option>
          <option value="expired" selected={@history_filter.status == "expired"}>Expired</option>
        </select>
      </.form>

      <%!-- History list --%>
      <%= if @history == [] do %>
        <p class="text-base-content/50 text-sm">No history entries found.</p>
      <% else %>
        <div class="space-y-2">
          <div
            :for={entry <- @history}
            id={"history-#{entry.id}"}
            class="card card-border bg-base-100 p-3"
          >
            <div class="flex items-center justify-between">
              <div class="flex items-center gap-2">
                <span class="badge badge-sm badge-outline">{entry.agent}</span>
                <span class="font-medium text-sm">{entry.action_type}</span>
                <span class={["badge badge-sm", status_badge_class(entry.status)]}>
                  {entry.status}
                </span>
              </div>
              <span class="text-xs text-base-content/50">
                {format_datetime(entry.inserted_at)}
              </span>
            </div>
            <div class="text-sm text-base-content/60 mt-1">
              {format_approval_payload(entry.payload)}
            </div>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  defp render_tab(%{active_tab: "meals"} = assigns) do
    ~H"""
    <div id="meals-view" class="space-y-6">
      <%!-- Weekly Meal Plan --%>
      <section id="meal-plan">
        <h2 class="text-lg font-semibold mb-3 flex items-center gap-2">
          <.icon name="hero-cake" class="size-5" /> Weekly Meal Plan
        </h2>
        <%= if @weekly_meals == [] do %>
          <p class="text-base-content/50 text-sm">No meals planned for this week yet.</p>
        <% else %>
          <div class="space-y-2">
            <div
              :for={meal <- @weekly_meals}
              id={"meal-#{meal.id}"}
              class="card card-border bg-base-100 p-3"
            >
              <%= if @editing_meal_id == meal.id do %>
                <.form
                  for={@meal_form}
                  id={"meal-edit-form-#{meal.id}"}
                  phx-submit="save_meal"
                  class="space-y-2"
                >
                  <.input field={@meal_form[:recipe_name]} type="text" label="Recipe" />
                  <.input field={@meal_form[:description]} type="text" label="Description" />
                  <div class="flex gap-2">
                    <button type="submit" class="btn btn-primary btn-sm">Save</button>
                    <button
                      type="button"
                      class="btn btn-ghost btn-sm"
                      phx-click="cancel_edit_meal"
                    >
                      Cancel
                    </button>
                  </div>
                </.form>
              <% else %>
                <div class="flex items-center justify-between">
                  <div>
                    <span class="badge badge-sm badge-outline mr-2">
                      {Elixir.Calendar.strftime(meal.date, "%a %b %d")}
                    </span>
                    <span class="badge badge-sm badge-ghost mr-2">{meal.meal_type}</span>
                    <span class="font-medium">{meal.recipe_name}</span>
                  </div>
                  <button
                    id={"edit-meal-#{meal.id}"}
                    phx-click="edit_meal"
                    phx-value-id={meal.id}
                    class="btn btn-ghost btn-xs"
                  >
                    <.icon name="hero-pencil-square" class="size-4" />
                  </button>
                </div>
                <p :if={meal.description} class="text-sm text-base-content/60 mt-1">
                  {meal.description}
                </p>
              <% end %>
            </div>
          </div>
        <% end %>
      </section>

      <%!-- Grocery List --%>
      <section id="grocery-list">
        <h2 class="text-lg font-semibold mb-3 flex items-center gap-2">
          <.icon name="hero-shopping-cart" class="size-5" /> Grocery List
        </h2>
        <%= if @grocery_items == [] do %>
          <p class="text-base-content/50 text-sm">No grocery items yet.</p>
        <% else %>
          <div class="space-y-1">
            <div
              :for={item <- @grocery_items}
              id={"grocery-#{item.id}"}
              class="flex items-center gap-3 p-2 rounded-lg hover:bg-base-200 transition-colors"
            >
              <button
                id={"grocery-check-#{item.id}"}
                phx-click="toggle_grocery"
                phx-value-id={item.id}
                class={[
                  "btn btn-circle btn-xs",
                  if(item.checked, do: "btn-success", else: "btn-ghost border-base-300")
                ]}
              >
                <.icon
                  :if={item.checked}
                  name="hero-check"
                  class="size-3"
                />
              </button>
              <span class={[
                "flex-1",
                if(item.checked, do: "line-through text-base-content/40")
              ]}>
                {item.ingredient}
              </span>
              <span :if={item.quantity} class="text-sm text-base-content/50">
                {item.quantity}{if(item.unit, do: " #{item.unit}", else: "")}
              </span>
            </div>
          </div>
        <% end %>
      </section>
    </div>
    """
  end

  defp render_tab(%{active_tab: "family"} = assigns) do
    ~H"""
    <div id="family-view" class="space-y-6">
      <h2 class="text-lg font-semibold flex items-center gap-2">
        <.icon name="hero-user-group" class="size-5" /> Family Board
      </h2>
      <%= if @family_members == [] do %>
        <p class="text-base-content/50 text-sm">No family members added yet.</p>
      <% else %>
        <div class="grid gap-4 sm:grid-cols-2">
          <div
            :for={member <- @family_members}
            id={"member-#{member.id}"}
            class="card card-border bg-base-100 p-4"
          >
            <div class="flex items-center gap-3 mb-3">
              <div class="avatar placeholder">
                <div class="bg-primary/10 text-primary rounded-full w-10 h-10">
                  <span class="text-lg">
                    {String.first(member.name)}
                  </span>
                </div>
              </div>
              <div>
                <h3 class="font-semibold">{member.name}</h3>
                <span class="text-sm text-base-content/60 capitalize">{member.relationship}</span>
              </div>
            </div>
            <p :if={member.school} class="text-sm text-base-content/60 mb-2">
              <.icon name="hero-academic-cap" class="size-3 inline" />
              {member.school}
              <span :if={member.grade} class="ml-1">({member.grade})</span>
            </p>
            <%= if member.activities == [] do %>
              <p class="text-xs text-base-content/40">No activities scheduled</p>
            <% else %>
              <div class="space-y-1 mt-2">
                <div
                  :for={activity <- member.activities}
                  id={"activity-detail-#{activity.id}"}
                  class="flex items-center justify-between text-sm bg-base-200 rounded-lg px-3 py-1.5"
                >
                  <span class="font-medium">{activity.name}</span>
                  <div class="flex items-center gap-2 text-base-content/60">
                    <span class="capitalize">{activity.day_of_week}</span>
                    <span>
                      {format_time(activity.start_time)} - {format_time(activity.end_time)}
                    </span>
                  </div>
                </div>
              </div>
            <% end %>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  defp render_tab(%{active_tab: "life_admin"} = assigns) do
    ~H"""
    <div id="life-admin-view" class="space-y-4">
      <h2 class="text-lg font-semibold flex items-center gap-2">
        <.icon name="hero-clipboard-document-check" class="size-5" /> LifeAdmin Radar
      </h2>
      <%= if @life_admin_items == [] do %>
        <p class="text-base-content/50 text-sm">No upcoming obligations. You're all clear!</p>
      <% else %>
        <div class="space-y-2">
          <div
            :for={item <- @life_admin_items}
            id={"item-#{item.id}"}
            class="card card-border bg-base-100 p-3"
          >
            <div class="flex items-start justify-between">
              <div class="flex-1">
                <div class="flex items-center gap-2 mb-1">
                  <span class="badge badge-sm badge-outline">{item.source_agent}</span>
                  <span class={[
                    "badge badge-sm",
                    urgency_class(item.deadline)
                  ]}>
                    {item.status}
                  </span>
                </div>
                <p class="font-medium">{item.description}</p>
                <p :if={item.deadline} class="text-xs text-base-content/50 mt-1">
                  <.icon name="hero-clock" class="size-3 inline" />
                  Due: {format_datetime(item.deadline)}
                </p>
              </div>
              <button
                id={"complete-item-#{item.id}"}
                phx-click="complete_item"
                phx-value-id={item.id}
                class="btn btn-success btn-sm ml-2"
              >
                <.icon name="hero-check" class="size-4" /> Done
              </button>
            </div>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  defp render_tab(%{active_tab: "health"} = assigns) do
    ~H"""
    <div id="health-view" class="space-y-4">
      <h2 class="text-lg font-semibold flex items-center gap-2">
        <.icon name="hero-heart" class="size-5" /> Health Records
      </h2>
      <%= if @health_records == [] do %>
        <p class="text-base-content/50 text-sm">No health records yet.</p>
      <% else %>
        <div class="space-y-2">
          <div
            :for={record <- @health_records}
            id={"health-#{record.id}"}
            class="card card-border bg-base-100 p-3"
          >
            <div class="flex items-center justify-between">
              <div>
                <span class="badge badge-sm badge-outline mr-2">{record.record_type}</span>
                <span class="font-medium">{record.description}</span>
              </div>
              <span :if={record.next_date} class="text-sm text-base-content/60">
                {Elixir.Calendar.strftime(record.next_date, "%b %d, %Y")}
              </span>
            </div>
            <p :if={record.provider} class="text-sm text-base-content/60 mt-1">
              {record.provider}
            </p>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  defp render_tab(%{active_tab: "finance"} = assigns) do
    ~H"""
    <div id="finance-view" class="space-y-6">
      <%!-- Bills --%>
      <section id="bills-section">
        <h2 class="text-lg font-semibold mb-3 flex items-center gap-2">
          <.icon name="hero-banknotes" class="size-5" /> Bills
        </h2>
        <%= if @bills == [] do %>
          <p class="text-base-content/50 text-sm">No bills tracked yet.</p>
        <% else %>
          <div class="space-y-2">
            <div
              :for={bill <- @bills}
              id={"bill-#{bill.id}"}
              class="card card-border bg-base-100 p-3"
            >
              <div class="flex items-center justify-between">
                <div class="flex items-center gap-2">
                  <span class="font-medium">{bill.payee}</span>
                  <span class={["badge badge-sm", bill_status_class(bill.status)]}>
                    {bill.status}
                  </span>
                </div>
                <div class="text-right">
                  <span class="font-semibold">${bill.amount}</span>
                  <p :if={bill.due_date} class="text-xs text-base-content/50">
                    Due {Elixir.Calendar.strftime(bill.due_date, "%b %d")}
                  </p>
                </div>
              </div>
            </div>
          </div>
        <% end %>
      </section>

      <%!-- Subscriptions --%>
      <section id="subscriptions-section">
        <h2 class="text-lg font-semibold mb-3 flex items-center gap-2">
          <.icon name="hero-arrow-path" class="size-5" /> Subscriptions
        </h2>
        <%= if @subscriptions == [] do %>
          <p class="text-base-content/50 text-sm">No subscriptions tracked yet.</p>
        <% else %>
          <div class="space-y-2">
            <div
              :for={sub <- @subscriptions}
              id={"sub-#{sub.id}"}
              class="card card-border bg-base-100 p-3"
            >
              <div class="flex items-center justify-between">
                <div>
                  <span class="font-medium">{sub.service_name}</span>
                  <span class="badge badge-sm badge-ghost ml-2">{sub.frequency}</span>
                </div>
                <div class="text-right">
                  <span class="font-semibold">${sub.amount}</span>
                  <p :if={sub.next_renewal_date} class="text-xs text-base-content/50">
                    Renews {Elixir.Calendar.strftime(sub.next_renewal_date, "%b %d")}
                  </p>
                </div>
              </div>
            </div>
          </div>
        <% end %>
      </section>
    </div>
    """
  end

  defp render_tab(%{active_tab: "social"} = assigns) do
    ~H"""
    <div id="social-view" class="space-y-6">
      <%!-- Contacts with birthdays --%>
      <section id="contacts-section">
        <h2 class="text-lg font-semibold mb-3 flex items-center gap-2">
          <.icon name="hero-globe-alt" class="size-5" /> Contacts
        </h2>
        <%= if @contacts == [] do %>
          <p class="text-base-content/50 text-sm">No contacts added yet.</p>
        <% else %>
          <div class="space-y-2">
            <div
              :for={contact <- @contacts}
              id={"contact-#{contact.id}"}
              class="card card-border bg-base-100 p-3"
            >
              <div class="flex items-center justify-between mb-1">
                <div>
                  <span class="font-medium">{contact.name}</span>
                  <span class="text-sm text-base-content/60 ml-2">({contact.relationship})</span>
                </div>
                <span :if={contact.birthday} class="text-sm text-base-content/60">
                  <.icon name="hero-cake" class="size-3 inline" />
                  {Elixir.Calendar.strftime(contact.birthday, "%b %d")}
                </span>
              </div>
              <%= if contact.gifts != [] do %>
                <div class="mt-2 border-t border-base-200 pt-2">
                  <p class="text-xs font-semibold text-base-content/50 mb-1">Gift History</p>
                  <div class="space-y-1">
                    <div
                      :for={gift <- Enum.take(contact.gifts, 3)}
                      class="text-sm text-base-content/70 flex justify-between"
                    >
                      <span>{gift.description}</span>
                      <span class="text-base-content/40">{gift.occasion}</span>
                    </div>
                  </div>
                </div>
              <% end %>
            </div>
          </div>
        <% end %>
      </section>

      <%!-- RSVPs --%>
      <section id="rsvps-section">
        <h2 class="text-lg font-semibold mb-3 flex items-center gap-2">
          <.icon name="hero-envelope" class="size-5" /> Upcoming RSVPs
        </h2>
        <%= if @rsvps == [] do %>
          <p class="text-base-content/50 text-sm">No RSVPs pending.</p>
        <% else %>
          <div class="space-y-2">
            <div
              :for={rsvp <- @rsvps}
              id={"rsvp-#{rsvp.id}"}
              class="card card-border bg-base-100 p-3"
            >
              <div class="flex items-center justify-between">
                <div>
                  <span class="font-medium">{rsvp.event_name}</span>
                  <span class="text-sm text-base-content/60 ml-2">hosted by {rsvp.host}</span>
                </div>
                <span class={["badge badge-sm", rsvp_status_class(rsvp.status)]}>
                  {rsvp.status}
                </span>
              </div>
              <div class="flex items-center gap-4 text-sm text-base-content/60 mt-1">
                <span :if={rsvp.date}>
                  <.icon name="hero-calendar-days" class="size-3 inline" />
                  {Elixir.Calendar.strftime(rsvp.date, "%b %d")}
                </span>
                <span :if={rsvp.deadline}>
                  RSVP by {Elixir.Calendar.strftime(rsvp.deadline, "%b %d")}
                </span>
              </div>
            </div>
          </div>
        <% end %>
      </section>
    </div>
    """
  end

  defp render_tab(%{active_tab: "habits"} = assigns) do
    ~H"""
    <div id="habits-view" class="space-y-4">
      <h2 class="text-lg font-semibold flex items-center gap-2">
        <.icon name="hero-fire" class="size-5" /> Habits & Routines
      </h2>
      <%= if @habits == [] do %>
        <p class="text-base-content/50 text-sm">No habits tracked yet.</p>
      <% else %>
        <div class="space-y-2">
          <div
            :for={habit <- @habits}
            id={"habit-#{habit.id}"}
            class="card card-border bg-base-100 p-3"
          >
            <div class="flex items-center justify-between">
              <div>
                <span class="font-medium">{habit.name}</span>
                <span class="badge badge-sm badge-ghost ml-2">{habit.goal_frequency}</span>
                <span :if={not habit.active} class="badge badge-sm badge-warning ml-1">
                  paused
                </span>
              </div>
              <div class="flex items-center gap-3">
                <div class="text-center">
                  <span class="text-lg font-bold text-primary">{habit.current_streak}</span>
                  <p class="text-xs text-base-content/50">streak</p>
                </div>
                <div class="text-center">
                  <span class="text-lg font-bold text-base-content/70">{habit.best_streak}</span>
                  <p class="text-xs text-base-content/50">best</p>
                </div>
              </div>
            </div>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  defp render_tab(%{active_tab: "preferences"} = assigns) do
    ~H"""
    <div id="preferences-view" class="space-y-4">
      <h2 class="text-lg font-semibold flex items-center gap-2">
        <.icon name="hero-cog-6-tooth" class="size-5" /> Learned Preferences
      </h2>
      <p class="text-sm text-base-content/60">
        Preferences are learned from your interactions.
        You can edit or remove any preference — removed learned preferences won't be re-learned.
      </p>
      <%= if @preferences == [] do %>
        <p class="text-base-content/50 text-sm">No preferences learned yet.</p>
      <% else %>
        <div class="space-y-2">
          <div
            :for={pref <- @preferences}
            id={"pref-#{pref.id}"}
            class="card card-border bg-base-100 p-3"
          >
            <%= if @editing_pref_id == pref.id do %>
              <.form
                for={@pref_form}
                id={"pref-edit-form-#{pref.id}"}
                phx-submit="save_pref"
                class="space-y-2"
              >
                <.input field={@pref_form[:value]} type="text" label="Value" />
                <div class="flex gap-2">
                  <button type="submit" class="btn btn-primary btn-sm">Save</button>
                  <button
                    type="button"
                    class="btn btn-ghost btn-sm"
                    phx-click="cancel_edit_pref"
                  >
                    Cancel
                  </button>
                </div>
              </.form>
            <% else %>
              <div class="flex items-center justify-between">
                <div class="flex items-center gap-2 flex-wrap">
                  <span class="badge badge-sm badge-outline">{pref.category}</span>
                  <span class={[
                    "badge badge-sm",
                    source_badge_class(pref.source)
                  ]}>
                    {pref.source}
                  </span>
                  <span class="font-medium">{pref.key}</span>
                  <span class="text-base-content/60">= {pref.value}</span>
                </div>
                <div class="flex items-center gap-1">
                  <span
                    class="text-xs text-base-content/40 mr-2"
                    title="Confidence score"
                  >
                    {Float.round(pref.confidence * 100, 0)}%
                  </span>
                  <button
                    id={"edit-pref-#{pref.id}"}
                    phx-click="edit_pref"
                    phx-value-id={pref.id}
                    class="btn btn-ghost btn-xs"
                  >
                    <.icon name="hero-pencil-square" class="size-4" />
                  </button>
                  <button
                    id={"delete-pref-#{pref.id}"}
                    phx-click="delete_pref"
                    phx-value-id={pref.id}
                    class="btn btn-ghost btn-xs text-error"
                    data-confirm="Delete this preference?"
                  >
                    <.icon name="hero-trash" class="size-4" />
                  </button>
                </div>
              </div>
            <% end %>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  defp render_tab(assigns) do
    ~H"""
    <div class="text-center py-12 text-base-content/50">
      <.icon name="hero-wrench-screwdriver" class="size-12 mx-auto mb-4" />
      <p class="text-lg">Coming soon</p>
      <p class="text-sm">This section is under construction.</p>
    </div>
    """
  end

  defp urgency_class(nil), do: "badge-ghost"

  defp urgency_class(%DateTime{} = deadline) do
    diff = DateTime.diff(deadline, DateTime.utc_now(), :hour)

    cond do
      diff < 24 -> "badge-error"
      diff < 72 -> "badge-warning"
      true -> "badge-ghost"
    end
  end

  defp bill_status_class(status) do
    case status do
      "paid" -> "badge-success"
      "overdue" -> "badge-error"
      "pending" -> "badge-warning"
      _ -> "badge-ghost"
    end
  end

  defp rsvp_status_class(status) do
    case status do
      "accepted" -> "badge-success"
      "declined" -> "badge-error"
      "pending" -> "badge-warning"
      _ -> "badge-ghost"
    end
  end

  defp format_approval_payload(payload) when is_map(payload) do
    payload
    |> Enum.map_join(", ", fn {k, v} -> "#{k}: #{v}" end)
  end

  defp format_approval_payload(_), do: ""
end
