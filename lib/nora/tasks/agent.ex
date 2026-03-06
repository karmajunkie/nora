defmodule Nora.Tasks.Agent do
  @moduledoc """
  GenServer agent for the tasks domain.

  Provides a public API for managing tasks across Todoist (personal) and
  Asana (work). Uses LLM-based smart routing to classify tasks as personal
  or work, and surfaces high-priority due-today tasks for the Briefing Agent.

  Mutations (create/complete) go through the ApprovalManager.
  """

  use GenServer

  alias Nora.Approval.Manager, as: ApprovalManager
  alias Nora.LLM
  alias Nora.Tasks

  require Logger

  # ── Public API ──────────────────────────────────────────────

  @doc "Start the Tasks Agent."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  List tasks for a user, optionally filtered by status or source.

  Returns `{:ok, tasks}`.
  """
  @spec list_tasks(integer(), keyword()) :: {:ok, [Tasks.Task.t()]}
  def list_tasks(user_id, opts \\ []) do
    GenServer.call(__MODULE__, {:list_tasks, user_id, opts})
  end

  @doc """
  Get high-priority tasks due today for a user.

  Returns `{:ok, tasks}` with priority 1-2 tasks due today.
  Used by the Briefing Agent.
  """
  @spec due_today_urgent(integer()) :: {:ok, [Tasks.Task.t()]}
  def due_today_urgent(user_id) do
    GenServer.call(__MODULE__, {:due_today_urgent, user_id})
  end

  @doc """
  Classify a task as personal or work using the LLM.

  Returns `{:ok, :personal}` or `{:ok, :work}`.
  """
  @spec classify_task(String.t()) :: {:ok, :personal | :work}
  def classify_task(task_text) do
    GenServer.call(__MODULE__, {:classify_task, task_text})
  end

  @doc """
  Propose creating a new task. Uses smart routing to determine
  whether it goes to Todoist (personal) or Asana (work).

  Goes through the ApprovalManager. Returns `{:ok, approval}` or `{:error, reason}`.
  """
  @spec propose_create_task(integer(), map()) ::
          {:ok, Nora.Approval.Approval.t()} | {:error, term()}
  def propose_create_task(user_id, task_attrs) do
    GenServer.call(__MODULE__, {:propose_create, user_id, task_attrs})
  end

  @doc """
  Propose completing a task.

  Goes through the ApprovalManager. Returns `{:ok, approval}` or `{:error, reason}`.
  """
  @spec propose_complete_task(integer(), integer()) ::
          {:ok, Nora.Approval.Approval.t()} | {:error, term()}
  def propose_complete_task(user_id, task_id) do
    GenServer.call(__MODULE__, {:propose_complete, user_id, task_id})
  end

  # ── Callbacks ───────────────────────────────────────────────

  @impl true
  def init(_opts) do
    {:ok, %{}}
  end

  @impl true
  def handle_call({:list_tasks, user_id, opts}, _from, state) do
    tasks = Tasks.list_tasks(user_id, opts)
    {:reply, {:ok, tasks}, state}
  end

  @impl true
  def handle_call({:due_today_urgent, user_id}, _from, state) do
    tasks = Tasks.due_today_urgent(user_id)
    {:reply, {:ok, tasks}, state}
  end

  @impl true
  def handle_call({:classify_task, task_text}, _from, state) do
    result = do_classify_task(task_text)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:propose_create, user_id, task_attrs}, _from, state) do
    result = do_propose_create(user_id, task_attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:propose_complete, user_id, task_id}, _from, state) do
    result = do_propose_complete(user_id, task_id)
    {:reply, result, state}
  end

  # ── Private ────────────────────────────────────────────────

  defp do_classify_task(task_text) do
    prompt =
      "Classify the following task as either 'personal' or 'work'. " <>
        "Respond with ONLY the word 'personal' or 'work', nothing else.\n\n" <>
        "Task: #{task_text}"

    case LLM.chat(prompt, []) do
      {:ok, response} ->
        classification = parse_classification(response)
        {:ok, classification}

      {:error, _reason} ->
        # Default to personal on LLM failure
        {:ok, :personal}
    end
  end

  defp do_propose_create(user_id, task_attrs) do
    title = task_attrs["title"] || task_attrs[:title]
    {:ok, classification} = do_classify_task(title)

    source = if classification == :work, do: :asana, else: :todoist

    payload = %{
      "title" => title,
      "description" => task_attrs["description"] || task_attrs[:description],
      "priority" => task_attrs["priority"] || task_attrs[:priority] || 4,
      "due_date" => task_attrs["due_date"] || task_attrs[:due_date],
      "source" => to_string(source),
      "classification" => to_string(classification)
    }

    callback = fn approved_payload ->
      execute_create(user_id, approved_payload)
    end

    ApprovalManager.request_approval("tasks", user_id, "create_task", payload, callback)
  end

  defp do_propose_complete(user_id, task_id) do
    case Tasks.get_task(task_id) do
      nil ->
        {:error, :task_not_found}

      task ->
        payload = %{
          "task_id" => task_id,
          "title" => task.title,
          "source" => to_string(task.source),
          "external_id" => task.external_id
        }

        callback = fn approved_payload ->
          execute_complete(user_id, approved_payload)
        end

        ApprovalManager.request_approval(
          "tasks",
          user_id,
          "complete_task",
          payload,
          callback
        )
    end
  end

  defp execute_create(user_id, payload) do
    source = String.to_existing_atom(payload["source"])

    task_attrs = %{
      user_id: user_id,
      source: source,
      title: payload["title"],
      description: payload["description"],
      priority: payload["priority"],
      due_date: parse_due_date(payload["due_date"]),
      status: :pending
    }

    case source do
      :todoist ->
        todoist_params = %{
          "content" => payload["title"],
          "description" => payload["description"] || "",
          "priority" => invert_priority(payload["priority"])
        }

        todoist_params =
          if payload["due_date"],
            do: Map.put(todoist_params, "due_date", payload["due_date"]),
            else: todoist_params

        case todoist_api().create_task(todoist_token(), todoist_params) do
          {:ok, todoist_response} ->
            Tasks.create_task(Map.put(task_attrs, :external_id, todoist_response["id"]))

          {:error, reason} ->
            Logger.error("Failed to create Todoist task: #{inspect(reason)}")
            {:error, reason}
        end

      :asana ->
        # Asana integration comes in step 2.8
        Tasks.create_task(task_attrs)
    end
  end

  defp execute_complete(_user_id, payload) do
    task_id = payload["task_id"]

    case Tasks.get_task(task_id) do
      nil ->
        {:error, :task_not_found}

      task ->
        complete_in_todoist(task)
        Tasks.update_task(task, %{status: :completed})
    end
  end

  defp complete_in_todoist(%{source: :todoist, external_id: ext_id}) when is_binary(ext_id) do
    case todoist_api().complete_task(todoist_token(), ext_id) do
      :ok -> :ok
      {:error, reason} -> Logger.warning("Todoist complete failed: #{inspect(reason)}")
    end
  end

  defp complete_in_todoist(_task), do: :ok

  defp parse_classification(response) do
    normalized = response |> String.trim() |> String.downcase()

    if String.contains?(normalized, "work") do
      :work
    else
      :personal
    end
  end

  defp parse_due_date(nil), do: nil

  defp parse_due_date(date) when is_binary(date) do
    case Date.from_iso8601(date) do
      {:ok, d} -> d
      _ -> nil
    end
  end

  defp parse_due_date(%Date{} = date), do: date

  # Invert external priority (4=urgent, 1=normal) to internal (1=urgent, 4=normal)
  defp invert_priority(1), do: 4
  defp invert_priority(2), do: 3
  defp invert_priority(3), do: 2
  defp invert_priority(4), do: 1
  defp invert_priority(_), do: 1

  defp todoist_api do
    Application.get_env(:nora, :todoist_api, Nora.Tasks.TodoistAPIClient)
  end

  defp todoist_token do
    Application.get_env(:nora, :todoist_api_token, "")
  end
end
