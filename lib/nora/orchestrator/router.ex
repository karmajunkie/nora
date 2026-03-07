defmodule Nora.Orchestrator.Router do
  @moduledoc """
  Routes parsed intents to the appropriate domain agent.

  Maintains a registry of available agents and their domains,
  maps intent actions to agent function calls, and handles
  the approval lifecycle and error recovery when agents are
  unavailable.
  """

  alias Nora.Calendar.Agent, as: CalendarAgent
  alias Nora.Config
  alias Nora.Family.Agent, as: FamilyAgent
  alias Nora.Orchestrator.{Intent, Response}
  alias Nora.Tasks.Agent, as: TaskAgent

  require Logger

  @agent_registry %{
    calendar: Nora.Calendar.Agent,
    family: Nora.Family.Agent,
    tasks: Nora.Tasks.Agent
  }

  # ── Public API ──────────────────────────────────────────────

  @doc """
  Returns the registry of available domain agents.
  """
  @spec available_agents() :: %{atom() => module()}
  def available_agents, do: @agent_registry

  @doc """
  Route an intent to the appropriate domain agent.

  Returns `{:ok, %Response{}}` with the result of the agent call,
  or `{:error, :not_routable}` if the domain has no registered agent.

  When an agent is down, returns a friendly error response instead of crashing.
  """
  @spec route(Intent.t(), integer()) :: {:ok, Response.t()} | {:error, :not_routable}
  def route(%Intent{} = intent, user_id) do
    case Map.get(@agent_registry, intent.domain) do
      nil ->
        {:error, :not_routable}

      _agent_module ->
        result = safe_dispatch(intent, user_id)
        {:ok, result}
    end
  end

  # ── Private ─────────────────────────────────────────────────

  defp safe_dispatch(intent, user_id) do
    dispatch(intent, user_id)
  catch
    :exit, {:noproc, _} ->
      agent_unavailable_response(intent.domain)

    :exit, {:normal, _} ->
      agent_unavailable_response(intent.domain)
  end

  defp dispatch(%Intent{domain: :calendar} = intent, user_id) do
    case intent.action do
      :create ->
        route_calendar_create(intent, user_id)

      :update ->
        route_calendar_update(intent, user_id)

      :delete ->
        route_calendar_delete(intent, user_id)

      :query ->
        route_calendar_query(intent, user_id)

      _other ->
        route_calendar_query(intent, user_id)
    end
  end

  defp dispatch(%Intent{domain: :family} = intent, user_id) do
    case intent.action do
      :create -> route_family_add(intent, user_id)
      :list -> route_family_list(intent, user_id)
      :query -> route_family_list(intent, user_id)
      _other -> route_family_list(intent, user_id)
    end
  end

  defp dispatch(%Intent{domain: :tasks} = intent, user_id) do
    if intent.target_user do
      route_task_delegation(intent, user_id)
    else
      case intent.action do
        :create ->
          route_task_create(intent, user_id)

        :list ->
          route_task_list(intent, user_id)

        :query ->
          route_task_list(intent, user_id)

        :update ->
          route_task_complete(intent, user_id)

        :delete ->
          route_task_complete(intent, user_id)

        _other ->
          route_task_list(intent, user_id)
      end
    end
  end

  # ── Calendar Routes ─────────────────────────────────────────

  defp route_calendar_create(intent, user_id) do
    event_attrs = intent.entities

    case CalendarAgent.propose_create_event(user_id, event_attrs) do
      {:ok, _approval} ->
        name = Config.assistant_name()
        title = event_attrs["title"] || "event"

        %Response{
          text:
            "#{name}: I've sent you an approval request to create \"#{title}\". Check your messages!",
          intent: intent,
          approval_pending: true
        }

      {:error, :no_google_token} ->
        %Response{
          text: "I need access to your Google Calendar first. Please connect it in settings.",
          intent: intent
        }

      {:error, reason} ->
        Logger.warning("Calendar create failed: #{inspect(reason)}")
        agent_error_response(:calendar, intent)
    end
  end

  defp route_calendar_update(intent, user_id) do
    event_id = intent.entities["event_id"]
    update_attrs = Map.drop(intent.entities, ["event_id"])

    case CalendarAgent.propose_update_event(user_id, event_id, update_attrs) do
      {:ok, _approval} ->
        name = Config.assistant_name()

        %Response{
          text:
            "#{name}: I've sent you an approval request to update this event. Check your messages!",
          intent: intent,
          approval_pending: true
        }

      {:error, reason} ->
        Logger.warning("Calendar update failed: #{inspect(reason)}")
        agent_error_response(:calendar, intent)
    end
  end

  defp route_calendar_delete(intent, user_id) do
    event_id = intent.entities["event_id"]

    case CalendarAgent.propose_delete_event(user_id, event_id) do
      {:ok, _approval} ->
        name = Config.assistant_name()

        %Response{
          text:
            "#{name}: I've sent you an approval request to delete this event. Check your messages!",
          intent: intent,
          approval_pending: true
        }

      {:error, reason} ->
        Logger.warning("Calendar delete failed: #{inspect(reason)}")
        agent_error_response(:calendar, intent)
    end
  end

  defp route_calendar_query(intent, user_id) do
    {start_dt, end_dt} = parse_query_range(intent.entities)

    case CalendarAgent.query_events(user_id, {start_dt, end_dt}) do
      {:ok, []} ->
        %Response{
          text: "You don't have any events scheduled in that time range.",
          intent: intent
        }

      {:ok, events} ->
        summary = format_events(events)

        %Response{
          text: summary,
          intent: intent
        }
    end
  end

  # ── Task Routes ─────────────────────────────────────────────

  defp route_task_create(intent, user_id) do
    task_attrs = intent.entities

    case TaskAgent.propose_create_task(user_id, task_attrs) do
      {:ok, _approval} ->
        name = Config.assistant_name()
        title = task_attrs["title"] || "task"

        %Response{
          text:
            "#{name}: I've sent you an approval request to add \"#{title}\" to your tasks. Check your messages!",
          intent: intent,
          approval_pending: true
        }

      {:error, reason} ->
        Logger.warning("Task create failed: #{inspect(reason)}")
        agent_error_response(:tasks, intent)
    end
  end

  defp route_task_list(intent, user_id) do
    case TaskAgent.list_tasks(user_id) do
      {:ok, []} ->
        %Response{
          text: "You don't have any tasks right now. Enjoy the free time!",
          intent: intent
        }

      {:ok, tasks} ->
        summary = format_tasks(tasks)

        %Response{
          text: summary,
          intent: intent
        }
    end
  end

  defp route_task_complete(intent, user_id) do
    task_id = intent.entities["task_id"]

    case TaskAgent.propose_complete_task(user_id, task_id) do
      {:ok, _approval} ->
        name = Config.assistant_name()

        %Response{
          text:
            "#{name}: I've sent you an approval request to complete this task. Check your messages!",
          intent: intent,
          approval_pending: true
        }

      {:error, reason} ->
        Logger.warning("Task complete failed: #{inspect(reason)}")
        agent_error_response(:tasks, intent)
    end
  end

  defp route_task_delegation(intent, user_id) do
    task_id = intent.entities["task_id"]
    target_user_id = intent.target_user

    case TaskAgent.delegate_task(user_id, task_id, target_user_id) do
      {:ok, _approval} ->
        name = Config.assistant_name()
        title = intent.entities["title"] || "task"

        %Response{
          text:
            "#{name}: I've sent a delegation request for \"#{title}\" to your partner for approval.",
          intent: intent,
          approval_pending: true
        }

      {:error, reason} ->
        Logger.warning("Task delegation failed: #{inspect(reason)}")
        agent_error_response(:tasks, intent)
    end
  end

  # ── Family Routes ───────────────────────────────────────────

  defp route_family_add(intent, user_id) do
    attrs = intent.entities
    name = attrs["name"] || "family member"

    case FamilyAgent.add_member(user_id, %{
           name: attrs["name"],
           relationship: attrs["relationship"] || "other"
         }) do
      {:ok, _member} ->
        assistant = Config.assistant_name()

        %Response{
          text: "#{assistant}: I've added #{name} to your family.",
          intent: intent
        }

      {:error, _reason} ->
        agent_error_response(:family, intent)
    end
  end

  defp route_family_list(intent, user_id) do
    case FamilyAgent.list_members(user_id) do
      {:ok, []} ->
        %Response{
          text: "You haven't added any family members yet.",
          intent: intent
        }

      {:ok, members} ->
        summary = format_family_members(members)

        %Response{
          text: summary,
          intent: intent
        }
    end
  end

  # ── Formatting Helpers ──────────────────────────────────────

  defp format_events(events) do
    header = "Here are your upcoming events:\n"

    items =
      Enum.map_join(events, "\n", fn event ->
        time = Calendar.strftime(event.start_time, "%b %d at %I:%M %p")
        "- #{event.title} (#{time})"
      end)

    header <> items
  end

  defp format_family_members(members) do
    header = "Here are your family members:\n"

    items =
      Enum.map_join(members, "\n", fn member ->
        school_info = if member.school, do: " (#{member.school})", else: ""
        "- #{member.name} (#{member.relationship})#{school_info}"
      end)

    header <> items
  end

  defp format_tasks(tasks) do
    header = "Here are your tasks:\n"

    items =
      Enum.map_join(tasks, "\n", fn task ->
        status = if task.status == :completed, do: "[done]", else: "[#{task.status}]"
        "- #{status} #{task.title}"
      end)

    header <> items
  end

  defp parse_query_range(entities) do
    start_dt =
      case entities["start_time"] do
        nil -> DateTime.utc_now() |> DateTime.add(-86_400)
        dt_string -> parse_datetime(dt_string)
      end

    end_dt =
      case entities["end_time"] do
        nil -> DateTime.utc_now() |> DateTime.add(86_400 * 7)
        dt_string -> parse_datetime(dt_string)
      end

    {start_dt, end_dt}
  end

  defp parse_datetime(dt_string) when is_binary(dt_string) do
    {:ok, dt, _offset} = DateTime.from_iso8601(dt_string)
    dt
  end

  # ── Error Responses ─────────────────────────────────────────

  defp agent_unavailable_response(domain) do
    name = Config.assistant_name()

    %Response{
      text:
        "#{name}: I'm having trouble reaching the #{domain} service right now. Please try again in a moment.",
      intent: nil
    }
  end

  defp agent_error_response(domain, intent) do
    name = Config.assistant_name()

    %Response{
      text: "#{name}: I ran into an issue with the #{domain} service. Please try again.",
      intent: intent
    }
  end
end
