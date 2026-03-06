defmodule Nora.Tasks.SyncWorker do
  @moduledoc """
  Oban worker that syncs tasks from Todoist and Asana into the local cache.

  Periodically pulls active tasks from both services for a given user and
  upserts them into the local database.
  """

  use Oban.Worker,
    queue: :tasks,
    max_attempts: 3

  alias Nora.Tasks

  require Logger

  @impl Oban.Worker
  @doc "Sync Todoist and Asana tasks for a user into the local cache."
  @spec perform(Oban.Job.t()) :: :ok | {:error, term()}
  def perform(%Oban.Job{args: %{"user_id" => user_id}}) do
    sync_todoist(user_id)
    sync_asana(user_id)
    :ok
  end

  defp sync_todoist(user_id) do
    case todoist_api().list_tasks(todoist_token(), []) do
      {:ok, todoist_tasks} ->
        sync_todoist_tasks(user_id, todoist_tasks)

      {:error, reason} ->
        Logger.error("Todoist sync failed for user #{user_id}: #{inspect(reason)}")
    end
  end

  defp sync_todoist_tasks(user_id, todoist_tasks) do
    Enum.each(todoist_tasks, fn todoist_task ->
      case Tasks.upsert_from_todoist(user_id, todoist_task) do
        {:ok, _task} ->
          :ok

        {:error, reason} ->
          Logger.warning(
            "Failed to upsert Todoist task #{todoist_task["id"]} for user #{user_id}: #{inspect(reason)}"
          )
      end
    end)
  end

  defp sync_asana(user_id) do
    case asana_api().list_tasks(asana_token(), []) do
      {:ok, asana_tasks} ->
        sync_asana_tasks(user_id, asana_tasks)

      {:error, reason} ->
        Logger.warning("Asana sync failed for user #{user_id}: #{inspect(reason)}")
    end
  end

  defp sync_asana_tasks(user_id, asana_tasks) do
    Enum.each(asana_tasks, fn asana_task ->
      case Tasks.upsert_from_asana(user_id, asana_task) do
        {:ok, _task} ->
          :ok

        {:error, reason} ->
          Logger.warning(
            "Failed to upsert Asana task #{asana_task["gid"]} for user #{user_id}: #{inspect(reason)}"
          )
      end
    end)
  end

  defp todoist_api do
    Application.get_env(:nora, :todoist_api, Nora.Tasks.TodoistAPIClient)
  end

  defp todoist_token do
    Application.get_env(:nora, :todoist_api_token, "")
  end

  defp asana_api do
    Application.get_env(:nora, :asana_api, Nora.Tasks.AsanaAPIClient)
  end

  defp asana_token do
    Application.get_env(:nora, :asana_api_token, "")
  end
end
