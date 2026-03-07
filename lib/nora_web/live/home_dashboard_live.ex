defmodule NoraWeb.HomeDashboardLive do
  @moduledoc """
  Family home display optimized for an always-on TV or Raspberry Pi.

  Shows only shared, family-level information in a glanceable layout:
  - Today's schedule per family member
  - Current weather conditions
  - Tonight's dinner from the meal plan
  - Active task assignments
  - Event countdowns
  - Family message board

  No authentication required (local network only). Subscribes to
  PubSub for real-time updates. Includes a night mode for dimming
  the display after a configurable time.
  """

  use NoraWeb, :live_view

  alias Nora.Accounts
  alias Nora.Calendar
  alias Nora.Config
  alias Nora.Family
  alias Nora.Home
  alias Nora.Meals
  alias Nora.Services.Weather
  alias Nora.Tasks

  # ── Lifecycle ────────────────────────────────────────────────

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Nora.PubSub, "home_display")
      Phoenix.PubSub.subscribe(Nora.PubSub, "household:shared")
      # Refresh data every minute for clock and staleness
      :timer.send_interval(60_000, self(), :tick)
    end

    socket =
      socket
      |> assign(:night_mode, false)
      |> assign(:assistant_name, Config.assistant_name())
      |> assign(:now, DateTime.utc_now())
      |> load_all_data()

    {:ok, socket}
  end

  # ── Events ──────────────────────────────────────────────────

  @impl true
  def handle_event("toggle_night_mode", _params, socket) do
    {:noreply, assign(socket, :night_mode, !socket.assigns.night_mode)}
  end

  # ── PubSub handlers ────────────────────────────────────────

  @impl true
  def handle_info(:tick, socket) do
    {:noreply, socket |> assign(:now, DateTime.utc_now()) |> load_all_data()}
  end

  def handle_info({:message_posted, _message}, socket) do
    {:noreply, assign(socket, :messages, Home.list_active_messages())}
  end

  def handle_info({:meal_updated, _}, socket) do
    {:noreply, load_dinner(socket)}
  end

  def handle_info({:meal_created, _}, socket) do
    {:noreply, load_dinner(socket)}
  end

  def handle_info({:calendar_updated, _}, socket) do
    {:noreply, socket |> load_schedule() |> load_countdowns()}
  end

  def handle_info({:tasks_updated, _}, socket) do
    {:noreply, load_tasks(socket)}
  end

  def handle_info({:member_updated, _}, socket) do
    {:noreply, load_family(socket)}
  end

  def handle_info({:member_created, _}, socket) do
    {:noreply, load_family(socket)}
  end

  def handle_info({:activity_updated, _}, socket) do
    {:noreply, load_family(socket)}
  end

  def handle_info(_msg, socket) do
    {:noreply, socket}
  end

  # ── Data Loading ───────────────────────────────────────────

  defp load_all_data(socket) do
    socket
    |> load_schedule()
    |> load_weather()
    |> load_dinner()
    |> load_tasks()
    |> load_countdowns()
    |> load_family()
    |> assign(:messages, Home.list_active_messages())
  end

  defp load_schedule(socket) do
    users = Accounts.list_household_users()
    today = Date.utc_today()
    {start_dt, end_dt} = day_range(today)

    schedule =
      Enum.map(users, fn user ->
        events =
          user.id
          |> Calendar.list_events(start_dt, end_dt)
          |> Enum.map(&apply_home_privacy/1)
          |> Enum.reject(&is_nil/1)

        %{user: user, events: events}
      end)

    assign(socket, :schedule, schedule)
  end

  defp load_weather(socket) do
    weather =
      case Weather.get_today() do
        {:ok, forecast} -> forecast
        {:error, _} -> nil
      end

    assign(socket, :weather, weather)
  end

  defp load_dinner(socket) do
    today = Date.utc_today()
    meals = Meals.list_meals_for_date_range(today, today)
    dinner = Enum.find(meals, fn m -> m.meal_type == "dinner" end)
    assign(socket, :dinner, dinner)
  end

  defp load_tasks(socket) do
    users = Accounts.list_household_users()
    today = Date.utc_today()

    tasks =
      Enum.flat_map(users, fn user ->
        user.id
        |> Tasks.due_today_urgent(today)
        |> Enum.filter(fn t -> t.privacy_tier in [:shared, :strategic] end)
        |> Enum.map(fn t -> Map.put(t, :user, user) end)
      end)

    assign(socket, :tasks, tasks)
  end

  defp load_countdowns(socket) do
    users = Accounts.list_household_users()
    today = Date.utc_today()
    future_start = DateTime.new!(Date.add(today, 1), ~T[00:00:00], "Etc/UTC")
    future_end = DateTime.new!(Date.add(today, 14), ~T[00:00:00], "Etc/UTC")

    countdowns =
      users
      |> Enum.flat_map(fn user ->
        user.id
        |> Calendar.list_events(future_start, future_end)
        |> Enum.filter(fn e -> e.privacy_tier == :shared end)
      end)
      |> Enum.uniq_by(fn e -> e.title end)
      |> Enum.sort_by(fn e -> e.start_time end)
      |> Enum.take(5)
      |> Enum.map(fn e ->
        days = Date.diff(DateTime.to_date(e.start_time), today)
        Map.put(e, :days_until, days)
      end)

    assign(socket, :countdowns, countdowns)
  end

  defp load_family(socket) do
    members = Family.list_all_members()
    day_of_week = Date.utc_today() |> Date.day_of_week() |> day_name()
    activities = Family.list_activities_for_day(day_of_week)

    members_with_activities =
      Enum.map(members, fn member ->
        member_activities = Enum.filter(activities, fn a -> a.member_id == member.id end)
        %{member: member, activities: member_activities}
      end)

    assign(socket, :family_members, members_with_activities)
  end

  # ── Privacy ────────────────────────────────────────────────

  defp apply_home_privacy(event) do
    case event.privacy_tier do
      :shared -> event
      :strategic -> %{event | title: "Appointment", location: nil, attendees: []}
      :private -> nil
    end
  end

  # ── Helpers ────────────────────────────────────────────────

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

  defp format_clock(%DateTime{} = dt) do
    Elixir.Calendar.strftime(dt, "%H:%M")
  end

  defp format_date(%DateTime{} = dt) do
    Elixir.Calendar.strftime(dt, "%A, %B %d")
  end

  defp countdown_label(1), do: "1 day"
  defp countdown_label(days), do: "#{days} days"

  defp message_author(%{user: nil}), do: Config.assistant_name()
  defp message_author(%{user: user}), do: user.email |> String.split("@") |> hd()

  defp weather_icon(nil), do: "hero-cloud"

  defp weather_icon(conditions) do
    cond do
      String.contains?(conditions, "rain") -> "hero-cloud"
      String.contains?(conditions, "snow") -> "hero-cloud"
      String.contains?(conditions, "clear") -> "hero-sun"
      String.contains?(conditions, "cloud") -> "hero-cloud"
      true -> "hero-sun"
    end
  end

  defp user_display_name(user) do
    user.email |> String.split("@") |> hd() |> String.capitalize()
  end

  # ── Render ─────────────────────────────────────────────────

  @impl true
  def render(assigns) do
    ~H"""
    <div
      id="home-display"
      class={[
        "min-h-screen p-6 transition-all duration-500",
        if(@night_mode,
          do: "bg-black text-gray-600",
          else: "bg-gray-950 text-gray-100"
        )
      ]}
    >
      <%= if @night_mode do %>
        <%!-- Night mode: clock only --%>
        <div class="flex flex-col items-center justify-center min-h-screen">
          <div class="text-8xl font-light tracking-wider text-gray-500">
            {format_clock(@now)}
          </div>
          <div class="text-xl text-gray-600 mt-4">
            {format_date(@now)}
          </div>
          <button
            id="night-mode-toggle"
            phx-click="toggle_night_mode"
            class="mt-8 text-gray-700 hover:text-gray-500 transition-colors"
          >
            <.icon name="hero-sun" class="size-8" />
          </button>
        </div>
      <% else %>
        <%!-- Header --%>
        <div class="flex items-center justify-between mb-6">
          <div>
            <h1 class="text-3xl font-bold text-white">
              {@assistant_name} Home Display
            </h1>
            <p class="text-gray-400 text-lg">{format_date(@now)}</p>
          </div>
          <div class="flex items-center gap-4">
            <span class="text-4xl font-light text-white">{format_clock(@now)}</span>
            <button
              id="night-mode-toggle"
              phx-click="toggle_night_mode"
              class="text-gray-400 hover:text-white transition-colors"
            >
              <.icon name="hero-moon" class="size-6" />
            </button>
          </div>
        </div>

        <%!-- Main grid --%>
        <div class="grid grid-cols-1 lg:grid-cols-3 gap-6">
          <%!-- Left column: Schedule --%>
          <div class="lg:col-span-2">
            {render_schedule(assigns)}
          </div>

          <%!-- Right column: Weather + Dinner --%>
          <div class="space-y-6">
            {render_weather(assigns)}
            {render_dinner(assigns)}
          </div>
        </div>

        <%!-- Bottom row --%>
        <div class="grid grid-cols-1 lg:grid-cols-3 gap-6 mt-6">
          {render_tasks(assigns)}
          {render_countdowns(assigns)}
          {render_messages(assigns)}
        </div>
      <% end %>
    </div>
    """
  end

  # ── Section Renderers ──────────────────────────────────────

  defp render_schedule(assigns) do
    ~H"""
    <section id="schedule-section" class="bg-gray-900 rounded-2xl p-5">
      <h2 class="text-xl font-semibold text-white mb-4 flex items-center gap-2">
        <.icon name="hero-calendar-days" class="size-6 text-blue-400" /> Today's Schedule
      </h2>
      <div class="grid grid-cols-1 md:grid-cols-2 gap-4">
        <div :for={entry <- @schedule} class="space-y-2">
          <h3 class="text-sm font-medium text-blue-300 uppercase tracking-wide">
            {user_display_name(entry.user)}
          </h3>
          <%= if entry.events == [] do %>
            <p class="text-gray-500 text-sm">No events today</p>
          <% else %>
            <div
              :for={event <- entry.events}
              class="flex items-center gap-3 text-lg"
            >
              <span class="text-blue-400 font-mono text-sm min-w-[3.5rem]">
                {format_time(event.start_time)}
              </span>
              <span class="text-gray-200">{event.title}</span>
            </div>
          <% end %>
        </div>
      </div>
    </section>
    """
  end

  defp render_weather(assigns) do
    ~H"""
    <section id="weather-section" class="bg-gray-900 rounded-2xl p-5">
      <h2 class="text-xl font-semibold text-white mb-3 flex items-center gap-2">
        <.icon name="hero-sun" class="size-6 text-yellow-400" /> Weather
      </h2>
      <%= if @weather do %>
        <div class="flex items-center gap-4">
          <.icon
            name={weather_icon(Map.get(@weather, :conditions, ""))}
            class="size-12 text-yellow-300"
          />
          <div>
            <div class="text-3xl font-light text-white">
              {Map.get(@weather, :high, "?")}° / {Map.get(@weather, :low, "?")}°
            </div>
            <div class="text-gray-400 capitalize">
              {Map.get(@weather, :conditions, "Unknown")}
            </div>
            <div :if={Map.get(@weather, :precipitation_chance)} class="text-sm text-blue-300">
              {Map.get(@weather, :precipitation_chance)}% rain
            </div>
          </div>
        </div>
      <% else %>
        <p class="text-gray-500">Weather data unavailable</p>
      <% end %>
    </section>
    """
  end

  defp render_dinner(assigns) do
    ~H"""
    <section id="dinner-section" class="bg-gray-900 rounded-2xl p-5">
      <h2 class="text-xl font-semibold text-white mb-3 flex items-center gap-2">
        <.icon name="hero-fire" class="size-6 text-orange-400" /> Tonight's Dinner
      </h2>
      <%= if @dinner do %>
        <p class="text-2xl text-white font-medium">{@dinner.recipe_name}</p>
        <p :if={@dinner.description} class="text-gray-400 mt-1">{@dinner.description}</p>
      <% else %>
        <p class="text-gray-500 text-lg">No dinner planned</p>
      <% end %>
    </section>
    """
  end

  defp render_tasks(assigns) do
    ~H"""
    <section id="tasks-section" class="bg-gray-900 rounded-2xl p-5">
      <h2 class="text-xl font-semibold text-white mb-3 flex items-center gap-2">
        <.icon name="hero-clipboard-document-list" class="size-6 text-green-400" /> Task Assignments
      </h2>
      <%= if @tasks == [] do %>
        <p class="text-gray-500">No tasks due today</p>
      <% else %>
        <div class="space-y-2">
          <div :for={task <- @tasks} class="flex items-center gap-3 text-lg">
            <span class="text-green-300 font-medium min-w-[5rem]">
              {user_display_name(task.user)}:
            </span>
            <span class="text-gray-200">{task.title}</span>
          </div>
        </div>
      <% end %>
    </section>
    """
  end

  defp render_countdowns(assigns) do
    ~H"""
    <section id="countdowns-section" class="bg-gray-900 rounded-2xl p-5">
      <h2 class="text-xl font-semibold text-white mb-3 flex items-center gap-2">
        <.icon name="hero-clock" class="size-6 text-purple-400" /> Coming Up
      </h2>
      <%= if @countdowns == [] do %>
        <p class="text-gray-500">No upcoming events</p>
      <% else %>
        <div class="space-y-2">
          <div :for={event <- @countdowns} class="flex items-center justify-between">
            <span class="text-gray-200 text-lg">{event.title}</span>
            <span class="text-purple-300 font-medium">
              in {countdown_label(event.days_until)}
            </span>
          </div>
        </div>
      <% end %>
    </section>
    """
  end

  defp render_messages(assigns) do
    ~H"""
    <section id="messages-section" class="bg-gray-900 rounded-2xl p-5">
      <h2 class="text-xl font-semibold text-white mb-3 flex items-center gap-2">
        <.icon name="hero-chat-bubble-left-right" class="size-6 text-pink-400" /> Message Board
      </h2>
      <%= if @messages == [] do %>
        <p class="text-gray-500">No messages</p>
      <% else %>
        <div class="space-y-3">
          <div :for={msg <- @messages} class="border-l-2 border-pink-500/30 pl-3">
            <p class="text-gray-200">{msg.content}</p>
            <p class="text-xs text-gray-500 mt-1">{message_author(msg)}</p>
          </div>
        </div>
      <% end %>
    </section>
    """
  end
end
