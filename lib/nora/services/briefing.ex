defmodule Nora.Services.Briefing do
  @moduledoc """
  Oban worker that compiles and sends a personalized morning briefing
  for each user via SMS.

  Queries all domain agents for relevant information:
  - Calendar events for today
  - High-priority / due-today tasks
  - Tier 2 email highlights
  - Tonight's dinner
  - Family logistics and activity conflicts

  Uses the LLM to generate a natural-language briefing from the
  structured data, then sends it via SMS. Scheduled per-user based
  on their configured `briefing_time` and `timezone`.
  """

  use Oban.Worker,
    queue: :briefing,
    max_attempts: 3

  alias Nora.Accounts
  alias Nora.Calendar
  alias Nora.Channels.SMS
  alias Nora.Config
  alias Nora.Email
  alias Nora.Family
  alias Nora.Finance
  alias Nora.LLM
  alias Nora.Meals
  alias Nora.Services.Weather
  alias Nora.Tasks

  require Logger

  @max_sms_length 1600

  @impl Oban.Worker
  @doc "Compile and send a morning briefing for the given user."
  @spec perform(Oban.Job.t()) :: :ok
  def perform(%Oban.Job{args: %{"user_id" => user_id}}) do
    user = Accounts.get_user!(user_id)
    today = Date.utc_today()

    data = gather_briefing_data(user, today)
    prompt = build_prompt(user, data)

    case LLM.chat(prompt, []) do
      {:ok, briefing_text} ->
        send_briefing(user, briefing_text)

      {:error, reason} ->
        Logger.warning("Briefing LLM failed for user #{user_id}: #{inspect(reason)}")
    end

    :ok
  end

  # ── Data Gathering ──────────────────────────────────────────

  @spec gather_briefing_data(Accounts.User.t(), Date.t()) :: map()
  defp gather_briefing_data(user, today) do
    %{
      events: fetch_events(user.id, today),
      tasks: fetch_tasks(user.id),
      emails: fetch_email_highlights(user.id),
      dinner: fetch_dinner(today),
      family: fetch_family_logistics(today),
      conflicts: fetch_conflicts(today),
      bills: fetch_bills_due(),
      weather: fetch_weather()
    }
  end

  defp fetch_events(user_id, today) do
    start_dt = DateTime.new!(today, ~T[00:00:00], "Etc/UTC")
    end_dt = DateTime.new!(Date.add(today, 1), ~T[00:00:00], "Etc/UTC")
    Calendar.list_events(user_id, start_dt, end_dt)
  end

  defp fetch_tasks(user_id) do
    Tasks.due_today_urgent(user_id)
  end

  defp fetch_email_highlights(user_id) do
    Email.list_messages(user_id, tier: :"2")
    |> Enum.take(5)
  end

  defp fetch_dinner(today) do
    Meals.list_meals_for_date_range(today, today)
    |> Enum.filter(&(&1.meal_type == "dinner"))
  end

  defp fetch_family_logistics(today) do
    day_name = today |> Date.day_of_week() |> day_of_week_name()
    members = Family.list_all_members()

    Enum.flat_map(members, fn member ->
      Family.list_activities(member.id)
      |> Enum.filter(&(&1.day_of_week == day_name))
      |> Enum.map(&Map.put(&1, :member_name, member.name))
    end)
  end

  defp fetch_conflicts(today) do
    day_name = today |> Date.day_of_week() |> day_of_week_name()
    Family.detect_conflicts(day_name)
  end

  defp fetch_bills_due do
    Finance.bills_due_soon(7)
  end

  defp fetch_weather do
    case Weather.get_today() do
      {:ok, data} -> data
      {:error, _} -> nil
    end
  catch
    :exit, _ -> nil
  end

  # ── Prompt Building ─────────────────────────────────────────

  defp build_prompt(user, data) do
    name = Config.assistant_name()

    sections = [
      build_calendar_section(data.events),
      build_tasks_section(data.tasks),
      build_email_section(data.emails),
      build_dinner_section(data.dinner),
      build_family_section(data.family),
      build_conflict_section(data.conflicts),
      build_bills_section(data.bills),
      build_weather_section(data.weather)
    ]

    section_text = Enum.join(sections, "\n\n")

    """
    You are #{name}, a family assistant. Generate a concise, warm morning briefing SMS \
    for #{user.email}. Keep it under 1500 characters. Use emoji section headers.

    Here is today's data:

    #{section_text}

    Rules:
    - Be concise but warm
    - Highlight urgent items first
    - Include all sections that have data
    - Skip sections with no data
    - End with an encouraging note
    """
  end

  defp build_calendar_section([]), do: "CALENDAR: No events today."

  defp build_calendar_section(events) do
    event_lines =
      Enum.map_join(events, "\n", fn e ->
        time = Elixir.Calendar.strftime(e.start_time, "%H:%M")
        "  - #{e.title} at #{time}"
      end)

    "CALENDAR:\n#{event_lines}"
  end

  defp build_tasks_section([]), do: "TASKS: No urgent tasks due today."

  defp build_tasks_section(tasks) do
    task_lines =
      Enum.map_join(tasks, "\n", fn t ->
        "  - #{t.title} (priority #{t.priority})"
      end)

    "TASKS:\n#{task_lines}"
  end

  defp build_email_section([]), do: "EMAIL: No notable emails."

  defp build_email_section(emails) do
    email_lines =
      Enum.map_join(emails, "\n", fn m ->
        "  - \"#{m.subject}\" from #{m.from}"
      end)

    "EMAIL HIGHLIGHTS:\n#{email_lines}"
  end

  defp build_dinner_section([]), do: "DINNER: No dinner planned."

  defp build_dinner_section(meals) do
    meal = List.first(meals)
    "DINNER: #{meal.recipe_name}"
  end

  defp build_family_section([]), do: "FAMILY: No family activities today."

  defp build_family_section(activities) do
    lines =
      Enum.map_join(activities, "\n", fn a ->
        location = if a.location, do: " at #{a.location}", else: ""
        "  - #{a.member_name}: #{a.name} #{Time.to_string(a.start_time)}#{location}"
      end)

    "FAMILY LOGISTICS:\n#{lines}"
  end

  defp build_conflict_section([]), do: ""

  defp build_conflict_section(conflicts) do
    lines =
      Enum.map_join(conflicts, "\n", fn group ->
        names = Enum.map_join(group, " & ", fn a -> "#{a.member.name}'s #{a.name}" end)
        "  - CONFLICT: #{names} overlap"
      end)

    "SCHEDULE CONFLICTS:\n#{lines}"
  end

  defp build_bills_section([]), do: ""

  defp build_bills_section(bills) do
    lines =
      Enum.map_join(bills, "\n", fn b ->
        due = if b.due_date, do: " due #{b.due_date}", else: ""
        "  - #{b.payee}: $#{b.amount}#{due}"
      end)

    "BILLS DUE:\n#{lines}"
  end

  defp build_weather_section(nil), do: ""

  defp build_weather_section(weather) when is_map(weather) do
    "WEATHER: #{weather.conditions}, High #{weather.high}°F / Low #{weather.low}°F, #{weather.precipitation_chance}% chance of rain"
  end

  defp build_weather_section(weather) when is_binary(weather), do: "WEATHER: #{weather}"

  # ── SMS Sending ─────────────────────────────────────────────

  defp send_briefing(user, briefing_text) do
    body = truncate_sms(briefing_text)

    case SMS.send_message(user.phone_number, body, []) do
      {:ok, _} ->
        Logger.info("Briefing sent to user #{user.id}")

      {:error, reason} ->
        Logger.warning("Failed to send briefing SMS to user #{user.id}: #{inspect(reason)}")
    end
  end

  defp truncate_sms(text) when byte_size(text) <= @max_sms_length, do: text

  defp truncate_sms(text) do
    text
    |> String.slice(0, @max_sms_length - 3)
    |> Kernel.<>("...")
  end

  # ── Helpers ─────────────────────────────────────────────────

  defp day_of_week_name(1), do: "monday"
  defp day_of_week_name(2), do: "tuesday"
  defp day_of_week_name(3), do: "wednesday"
  defp day_of_week_name(4), do: "thursday"
  defp day_of_week_name(5), do: "friday"
  defp day_of_week_name(6), do: "saturday"
  defp day_of_week_name(7), do: "sunday"
end
