defmodule Nora.Tasks.SyncWorker do
  @moduledoc """
  Oban worker that syncs tasks from Todoist into the local cache.

  Periodically pulls active tasks from Todoist for a given user and
  upserts them into the local database.
  """

  use Oban.Worker,
    queue: :tasks,
    max_attempts: 3

  alias Nora.Tasks

  require Logger

  @impl Oban.Worker
  @doc "Sync Todoist tasks for a user into the local cache."
  @spec perform(Oban.Job.t()) :: :ok | {:error, term()}
  def perform(%Oban.Job{args: %{"user_id" => user_id}}) do
    case todoist_api().list_tasks(todoist_token(), []) do
      {:ok, todoist_tasks} ->
        sync_tasks(user_id, todoist_tasks)
        :ok

      {:error, reason} ->
        Logger.error("Todoist sync failed for user #{user_id}: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp sync_tasks(user_id, todoist_tasks) do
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

  defp todoist_api do
    Application.get_env(:nora, :todoist_api, Nora.Tasks.TodoistAPIClient)
  end

  defp todoist_token do
    Application.get_env(:nora, :todoist_api_token, "")
  end
end
