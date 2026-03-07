defmodule Nora.Family.Agent do
  @moduledoc """
  GenServer agent for the family coordination domain.

  Provides a public API for managing family members, their recurring
  activities, and cross-schedule conflict detection. Subscribes to
  email triage events via PubSub to parse school-related emails for
  permission slips, schedule changes, and closures.
  """

  use GenServer

  alias Nora.Approval.Manager, as: ApprovalManager
  alias Nora.Config
  alias Nora.Family
  alias Nora.LLM

  require Logger

  # ── Public API ──────────────────────────────────────────────

  @doc "Start the Family Agent."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Add a family member.

  Returns `{:ok, member}` or `{:error, changeset}`.
  """
  @spec add_member(integer(), map()) ::
          {:ok, Family.Member.t()} | {:error, Ecto.Changeset.t()}
  def add_member(user_id, attrs) do
    GenServer.call(__MODULE__, {:add_member, user_id, attrs})
  end

  @doc """
  List family members for a user.

  Returns `{:ok, members}`.
  """
  @spec list_members(integer()) :: {:ok, [Family.Member.t()]}
  def list_members(user_id) do
    GenServer.call(__MODULE__, {:list_members, user_id})
  end

  @doc """
  List all family members across all household users (shared data).

  Returns `{:ok, members}`.
  """
  @spec list_all_members() :: {:ok, [Family.Member.t()]}
  def list_all_members do
    GenServer.call(__MODULE__, :list_all_members)
  end

  @doc """
  Get a specific family member by ID.

  Returns `{:ok, member}` or `{:error, :not_found}`.
  """
  @spec get_member(integer()) :: {:ok, Family.Member.t()} | {:error, :not_found}
  def get_member(member_id) do
    GenServer.call(__MODULE__, {:get_member, member_id})
  end

  @doc """
  Update a family member.

  Returns `{:ok, member}` or `{:error, changeset}`.
  """
  @spec update_member(integer(), map()) ::
          {:ok, Family.Member.t()} | {:error, Ecto.Changeset.t() | :not_found}
  def update_member(member_id, attrs) do
    GenServer.call(__MODULE__, {:update_member, member_id, attrs})
  end

  @doc """
  Add a recurring activity for a family member.

  Returns `{:ok, activity}` or `{:error, changeset}`.
  """
  @spec add_activity(integer(), map()) ::
          {:ok, Family.Activity.t()} | {:error, Ecto.Changeset.t()}
  def add_activity(member_id, attrs) do
    GenServer.call(__MODULE__, {:add_activity, member_id, attrs})
  end

  @doc """
  List activities for a family member.

  Returns `{:ok, activities}`.
  """
  @spec list_activities(integer()) :: {:ok, [Family.Activity.t()]}
  def list_activities(member_id) do
    GenServer.call(__MODULE__, {:list_activities, member_id})
  end

  @doc """
  Detect scheduling conflicts for a given day of week.

  Returns `{:ok, conflicts}` where each conflict is a group of
  overlapping activities from different family members.
  """
  @spec detect_conflicts(String.t()) :: {:ok, [[Family.Activity.t()]]}
  def detect_conflicts(day_of_week) do
    GenServer.call(__MODULE__, {:detect_conflicts, day_of_week})
  end

  @doc """
  Parse a school-related email using the LLM and take appropriate action.

  Extracts permission slips, schedule changes, and closures from the email
  content. Returns `{:ok, result}` with the parsed information.
  """
  @spec parse_school_email(map(), map()) :: {:ok, map()} | {:error, term()}
  def parse_school_email(user, message) do
    GenServer.call(__MODULE__, {:parse_school_email, user, message})
  end

  # ── Callbacks ───────────────────────────────────────────────

  @impl true
  def init(_opts) do
    Phoenix.PubSub.subscribe(Nora.PubSub, "email:triaged")
    {:ok, %{}}
  end

  @impl true
  def handle_call({:add_member, user_id, attrs}, _from, state) do
    attrs = Map.put(attrs, :user_id, user_id)
    result = Family.create_member(attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:list_members, user_id}, _from, state) do
    members = Family.list_members(user_id)
    {:reply, {:ok, members}, state}
  end

  @impl true
  def handle_call(:list_all_members, _from, state) do
    members = Family.list_all_members()
    {:reply, {:ok, members}, state}
  end

  @impl true
  def handle_call({:get_member, member_id}, _from, state) do
    case Family.get_member(member_id) do
      nil -> {:reply, {:error, :not_found}, state}
      member -> {:reply, {:ok, member}, state}
    end
  end

  @impl true
  def handle_call({:update_member, member_id, attrs}, _from, state) do
    case Family.get_member(member_id) do
      nil -> {:reply, {:error, :not_found}, state}
      member -> {:reply, Family.update_member(member, attrs), state}
    end
  end

  @impl true
  def handle_call({:add_activity, member_id, attrs}, _from, state) do
    attrs = Map.put(attrs, :member_id, member_id)
    result = Family.create_activity(attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:list_activities, member_id}, _from, state) do
    activities = Family.list_activities(member_id)
    {:reply, {:ok, activities}, state}
  end

  @impl true
  def handle_call({:detect_conflicts, day_of_week}, _from, state) do
    conflicts = Family.detect_conflicts(day_of_week)
    {:reply, {:ok, conflicts}, state}
  end

  @impl true
  def handle_call({:parse_school_email, user, message}, _from, state) do
    result = do_parse_school_email(user, message)
    {:reply, result, state}
  end

  @impl true
  def handle_info({:email_triaged, user, message}, state) do
    safe_handle_triaged_email(user, message)
    {:noreply, state}
  end

  # ── Private ────────────────────────────────────────────────

  defp safe_handle_triaged_email(user, message) do
    handle_triaged_email(user, message)
  catch
    :exit, reason ->
      Logger.debug("Family Agent: process exited during email event handling: #{inspect(reason)}")
  end

  defp handle_triaged_email(user, message) do
    # Only process Tier 1/2 emails that might be school-related
    if message.tier in [:"1", :"2"] do
      case do_parse_school_email(user, message) do
        {:ok, %{type: :closure}} ->
          # School closures should be Tier 1 — trigger SMS
          Logger.info("School closure detected from email #{message.id}")

        {:ok, %{type: :permission_slip} = result} ->
          # Propose a task for the permission slip
          propose_permission_slip_task(user, result)

        {:ok, _} ->
          :ok

        {:error, _} ->
          :ok
      end
    end
  end

  defp do_parse_school_email(user, message) do
    # Check if any family members attend schools
    members = Family.list_all_members()
    school_members = Enum.filter(members, &(&1.school && &1.school != ""))

    if school_members == [] do
      {:ok, %{type: :not_school_related}}
    else
      school_names = Enum.map(school_members, & &1.school) |> Enum.uniq()
      parse_with_llm(user, message, school_names)
    end
  end

  defp parse_with_llm(_user, message, school_names) do
    prompt = build_school_email_prompt(message, school_names)

    case LLM.chat(prompt, []) do
      {:ok, response} ->
        parse_school_response(response)

      {:error, reason} ->
        Logger.warning("Failed to parse school email: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp build_school_email_prompt(message, school_names) do
    schools = Enum.join(school_names, ", ")

    """
    You are analyzing an email that may be related to these schools: #{schools}

    From: #{message.from}
    Subject: #{message.subject || "(no subject)"}
    Preview: #{message.snippet || "(no preview)"}

    Classify this email as one of:
    - "permission_slip" if it mentions a permission slip, form to sign, or consent needed
    - "closure" if it mentions a school closure, snow day, or early dismissal
    - "schedule_change" if it mentions a change to school schedule or activities
    - "not_school_related" if it's not related to the listed schools

    If it's a permission_slip, also extract the due date if mentioned (YYYY-MM-DD format).
    If it's a closure, extract the date if mentioned (YYYY-MM-DD format).

    Respond in this exact format:
    TYPE: <type>
    DATE: <date or "none">
    SUMMARY: <brief summary>
    """
  end

  defp parse_school_response(response) do
    lines =
      response
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    type = extract_field(lines, "TYPE:")
    date = extract_field(lines, "DATE:")
    summary = extract_field(lines, "SUMMARY:")

    parsed_type = parse_school_type(type)
    parsed_date = parse_date(date)

    {:ok, %{type: parsed_type, date: parsed_date, summary: summary}}
  end

  defp extract_field(lines, prefix) do
    case Enum.find(lines, &String.starts_with?(&1, prefix)) do
      nil -> nil
      line -> line |> String.replace_prefix(prefix, "") |> String.trim()
    end
  end

  defp parse_school_type("permission_slip"), do: :permission_slip
  defp parse_school_type("closure"), do: :closure
  defp parse_school_type("schedule_change"), do: :schedule_change
  defp parse_school_type(_), do: :not_school_related

  defp parse_date(nil), do: nil
  defp parse_date("none"), do: nil

  defp parse_date(date_str) do
    case Date.from_iso8601(date_str) do
      {:ok, date} -> date
      _ -> nil
    end
  end

  defp propose_permission_slip_task(user, result) do
    name = Config.assistant_name()
    summary = result.summary || "Permission slip needs attention"

    payload = %{
      "title" => "Permission slip: #{summary}",
      "description" => "#{name} detected a permission slip in a school email.",
      "priority" => 2,
      "due_date" => if(result.date, do: Date.to_iso8601(result.date), else: nil),
      "source" => "todoist",
      "classification" => "personal"
    }

    callback = fn approved_payload ->
      Nora.Tasks.create_task(%{
        user_id: user.id,
        source: :todoist,
        title: approved_payload["title"],
        description: approved_payload["description"],
        priority: approved_payload["priority"],
        due_date: parse_date(approved_payload["due_date"]),
        status: :pending
      })
    end

    case ApprovalManager.request_approval("family", user.id, "create_task", payload, callback) do
      {:ok, _approval} ->
        :ok

      {:error, reason} ->
        Logger.warning("Failed to propose permission slip task: #{inspect(reason)}")
    end
  end
end
