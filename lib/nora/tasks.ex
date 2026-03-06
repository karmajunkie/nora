defmodule Nora.Tasks do
  @moduledoc """
  Context module for task persistence and queries.

  Provides CRUD operations for tasks, priority surfacing for due-today
  items, and sync support for external task services (Todoist, Asana).
  """

  import Ecto.Query

  alias Nora.Repo
  alias Nora.Tasks.Task

  # ── Public API ──────────────────────────────────────────────

  @doc """
  Create a new task.
  """
  @spec create_task(map()) :: {:ok, Task.t()} | {:error, Ecto.Changeset.t()}
  def create_task(attrs) do
    %Task{}
    |> Task.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Get a single task by ID. Returns nil if not found.
  """
  @spec get_task(integer()) :: Task.t() | nil
  def get_task(id) do
    Repo.get(Task, id)
  end

  @doc """
  Update an existing task.
  """
  @spec update_task(Task.t(), map()) :: {:ok, Task.t()} | {:error, Ecto.Changeset.t()}
  def update_task(%Task{} = task, attrs) do
    task
    |> Task.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete a task.
  """
  @spec delete_task(Task.t()) :: {:ok, Task.t()} | {:error, Ecto.Changeset.t()}
  def delete_task(%Task{} = task) do
    Repo.delete(task)
  end

  @doc """
  List tasks for a user, optionally filtered by status.
  """
  @spec list_tasks(integer(), keyword()) :: [Task.t()]
  def list_tasks(user_id, opts \\ []) do
    query =
      from(t in Task, where: t.user_id == ^user_id, order_by: [asc: t.due_date, asc: t.priority])

    query =
      case Keyword.get(opts, :status) do
        nil -> query
        status -> where(query, [t], t.status == ^status)
      end

    query =
      case Keyword.get(opts, :source) do
        nil -> query
        source -> where(query, [t], t.source == ^source)
      end

    Repo.all(query)
  end

  @doc """
  Get a task by its external ID and source.
  """
  @spec get_task_by_external_id(String.t(), atom()) :: Task.t() | nil
  def get_task_by_external_id(external_id, source) do
    Task
    |> where([t], t.external_id == ^external_id and t.source == ^source)
    |> Repo.one()
  end

  @doc """
  Return high-priority tasks due today for a user.

  Priority 1-2 tasks with today's due date and non-completed status.
  Used by the Briefing Agent for morning summaries.
  """
  @spec due_today_urgent(integer(), Date.t()) :: [Task.t()]
  def due_today_urgent(user_id, today \\ Date.utc_today()) do
    Task
    |> where([t], t.user_id == ^user_id)
    |> where([t], t.due_date == ^today)
    |> where([t], t.priority <= 2)
    |> where([t], t.status in [:pending, :in_progress])
    |> order_by([t], asc: t.priority)
    |> Repo.all()
  end

  @doc """
  Upsert a task from Todoist sync data.

  If a task with the same external_id and source exists, it is updated.
  Otherwise a new task is created.
  """
  @spec upsert_from_todoist(integer(), map()) :: {:ok, Task.t()} | {:error, Ecto.Changeset.t()}
  def upsert_from_todoist(user_id, todoist_task) do
    external_id = todoist_task["id"]

    attrs = %{
      user_id: user_id,
      source: :todoist,
      external_id: external_id,
      title: todoist_task["content"],
      description: todoist_task["description"],
      priority: map_todoist_priority(todoist_task["priority"]),
      due_date: parse_todoist_due(todoist_task["due"]),
      status: if(todoist_task["is_completed"], do: :completed, else: :pending),
      synced_at: DateTime.utc_now() |> DateTime.truncate(:second)
    }

    case get_task_by_external_id(external_id, :todoist) do
      nil -> create_task(attrs)
      existing -> update_task(existing, attrs)
    end
  end

  # ── Private ─────────────────────────────────────────────────

  # Invert external priority (4=urgent, 1=normal) to internal (1=urgent, 4=normal)
  defp map_todoist_priority(4), do: 1
  defp map_todoist_priority(3), do: 2
  defp map_todoist_priority(2), do: 3
  defp map_todoist_priority(_), do: 4

  defp parse_todoist_due(nil), do: nil

  defp parse_todoist_due(%{"date" => date_str}) do
    case Date.from_iso8601(date_str) do
      {:ok, date} -> date
      _ -> nil
    end
  end

  defp parse_todoist_due(_), do: nil
end
