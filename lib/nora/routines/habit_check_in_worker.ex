defmodule Nora.Routines.HabitCheckInWorker do
  @moduledoc """
  Oban worker that sends habit check-in prompts via SMS.

  Runs daily. For each active habit, sends a light accountability
  message. If a habit has been ignored 5+ times consecutively,
  sends a backoff message asking if the user wants to pause.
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

      Enum.each(habits, fn habit ->
        send_check_in(user, habit)
      end)
    end)

    :ok
  end

  # ── Private ─────────────────────────────────────────────

  defp send_check_in(user, habit) do
    name = Config.assistant_name()

    body =
      if Routines.should_backoff?(habit) do
        "#{name}: I've noticed you haven't been tracking \"#{habit.name}\" lately. " <>
          "Want me to pause reminders? Reply YES to pause."
      else
        "#{name}: Did you get your #{habit.name} in today? Reply Y/N"
      end

    case SMS.send_message(user.phone_number, body, []) do
      {:ok, _} ->
        Logger.info("Sent habit check-in for '#{habit.name}' to user #{user.id}")
        # Increment backoff (will be reset when user responds)
        Routines.increment_backoff(habit)

      {:error, reason} ->
        Logger.warning(
          "Failed to send habit check-in for '#{habit.name}' to user #{user.id}: #{inspect(reason)}"
        )
    end
  end
end
