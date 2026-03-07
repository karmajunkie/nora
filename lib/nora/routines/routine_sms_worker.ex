defmodule Nora.Routines.RoutineSmsWorker do
  @moduledoc """
  Oban worker that sends routine checklists via SMS.

  Runs on a schedule. For each active routine, sends the checklist
  to all assigned users. Also creates a LifeAdmin item for tracking.
  """

  use Oban.Worker,
    queue: :routines,
    max_attempts: 3

  alias Nora.Accounts.User
  alias Nora.Channels.SMS
  alias Nora.Config
  alias Nora.Repo
  alias Nora.Routines
  alias Nora.Routines.Routine

  require Logger

  @impl Oban.Worker
  @spec perform(Oban.Job.t()) :: :ok
  def perform(%Oban.Job{}) do
    routines = Routines.list_active_routines()

    Enum.each(routines, fn routine ->
      send_routine_checklist(routine)
    end)

    :ok
  end

  # ── Private ─────────────────────────────────────────────

  defp send_routine_checklist(routine) do
    user_ids = Routine.decode_assigned_user_ids(routine)
    items = Routine.decode_checklist_items(routine)
    name = Config.assistant_name()

    body = build_checklist_message(name, routine.name, items)

    users = load_users(user_ids)

    Enum.each(users, fn user ->
      case SMS.send_message(user.phone_number, body, []) do
        {:ok, _} ->
          Logger.info("Sent routine '#{routine.name}' to user #{user.id}")

        {:error, reason} ->
          Logger.warning(
            "Failed to send routine '#{routine.name}' to user #{user.id}: #{inspect(reason)}"
          )
      end
    end)
  end

  defp build_checklist_message(name, routine_name, items) do
    checklist =
      items
      |> Enum.with_index(1)
      |> Enum.map_join("\n", fn {item, idx} -> "#{idx}. #{item}" end)

    "#{name}: #{routine_name}\n#{checklist}"
  end

  defp load_users([]), do: Repo.all(User)

  defp load_users(user_ids) do
    import Ecto.Query
    User |> where([u], u.id in ^user_ids) |> Repo.all()
  end
end
