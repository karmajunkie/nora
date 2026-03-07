defmodule Nora.Routines.WeeklySummaryWorker do
  @moduledoc """
  Oban worker that sends weekly habit summaries via SMS.

  Runs once per week. For each user with active habits, sends a
  summary of their completion rates and streaks over the past week.
  """

  use Oban.Worker,
    queue: :routines,
    max_attempts: 3

  alias Nora.Accounts.User
  alias Nora.Channels.SMS
  alias Nora.Config
  alias Nora.Repo
  alias Nora.Routines

  require Logger

  @impl Oban.Worker
  @spec perform(Oban.Job.t()) :: :ok
  def perform(%Oban.Job{}) do
    users = Repo.all(User)

    Enum.each(users, fn user ->
      habits = Routines.list_active_habits_for_user(user.id)

      if habits != [] do
        send_summary(user, habits)
      end
    end)

    :ok
  end

  # ── Private ─────────────────────────────────────────────

  defp send_summary(user, habits) do
    name = Config.assistant_name()
    summaries = Enum.map(habits, &build_habit_line/1)
    body = "#{name}: Weekly habit recap:\n#{Enum.join(summaries, "\n")}"

    case SMS.send_message(user.phone_number, body, []) do
      {:ok, _} ->
        Logger.info("Sent weekly habit summary to user #{user.id}")

      {:error, reason} ->
        Logger.warning("Failed to send weekly summary to user #{user.id}: #{inspect(reason)}")
    end
  end

  defp build_habit_line(habit) do
    rate = Routines.weekly_completion_rate(habit.id, 1)
    pct = round(rate * 100)

    case Routines.parse_goal_frequency(habit.goal_frequency) do
      {:ok, goal, :week} ->
        days_completed = round(rate * 7)
        "- #{habit.name}: #{days_completed}/#{goal} days this week (#{pct}%)"

      _ ->
        "- #{habit.name}: #{pct}% this week"
    end
  end
end
