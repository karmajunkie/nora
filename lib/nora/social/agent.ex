defmodule Nora.Social.Agent do
  @moduledoc """
  GenServer agent for the social domain.

  Provides a public API for managing contacts, gifts, and RSVPs.
  Subscribes to email triage events via PubSub to detect event
  invitations using the LLM. Feeds birthday reminders and RSVP
  deadlines into the LifeAdmin queue.
  """

  use GenServer

  alias Nora.Config
  alias Nora.LifeAdmin
  alias Nora.LLM
  alias Nora.Social

  require Logger

  @extractable_tiers [:"1", :"2"]

  # ── Public API ──────────────────────────────────────────────

  @doc "Start the Social Agent."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Add a contact.

  Returns `{:ok, contact}` or `{:error, changeset}`.
  """
  @spec add_contact(map()) :: {:ok, Social.Contact.t()} | {:error, Ecto.Changeset.t()}
  def add_contact(attrs) do
    GenServer.call(__MODULE__, {:add_contact, attrs})
  end

  @doc """
  List all contacts (shared data).

  Returns `{:ok, contacts}`.
  """
  @spec list_contacts() :: {:ok, [Social.Contact.t()]}
  def list_contacts do
    GenServer.call(__MODULE__, :list_contacts)
  end

  @doc """
  Get a contact by ID.

  Returns `{:ok, contact}` or `{:error, :not_found}`.
  """
  @spec get_contact(integer()) :: {:ok, Social.Contact.t()} | {:error, :not_found}
  def get_contact(contact_id) do
    GenServer.call(__MODULE__, {:get_contact, contact_id})
  end

  @doc """
  Update a contact.

  Returns `{:ok, contact}` or `{:error, changeset | :not_found}`.
  """
  @spec update_contact(integer(), map()) ::
          {:ok, Social.Contact.t()} | {:error, Ecto.Changeset.t() | :not_found}
  def update_contact(contact_id, attrs) do
    GenServer.call(__MODULE__, {:update_contact, contact_id, attrs})
  end

  @doc """
  Delete a contact.

  Returns `{:ok, contact}` or `{:error, :not_found}`.
  """
  @spec delete_contact(integer()) :: {:ok, Social.Contact.t()} | {:error, :not_found}
  def delete_contact(contact_id) do
    GenServer.call(__MODULE__, {:delete_contact, contact_id})
  end

  @doc """
  Add a gift for a contact.

  Returns `{:ok, gift}` or `{:error, changeset}`.
  """
  @spec add_gift(map()) :: {:ok, Social.Gift.t()} | {:error, Ecto.Changeset.t()}
  def add_gift(attrs) do
    GenServer.call(__MODULE__, {:add_gift, attrs})
  end

  @doc """
  Get gift history for a contact.

  Returns `{:ok, gifts}`.
  """
  @spec gift_history(integer()) :: {:ok, [Social.Gift.t()]}
  def gift_history(contact_id) do
    GenServer.call(__MODULE__, {:gift_history, contact_id})
  end

  @doc """
  Get gift memory summary for a contact.

  Returns a human-readable string summarizing well-received gifts.
  """
  @spec gift_memory(integer()) :: {:ok, String.t()}
  def gift_memory(contact_id) do
    GenServer.call(__MODULE__, {:gift_memory, contact_id})
  end

  @doc """
  Add an RSVP.

  Returns `{:ok, rsvp}` or `{:error, changeset}`.
  """
  @spec add_rsvp(map()) :: {:ok, Social.Rsvp.t()} | {:error, Ecto.Changeset.t()}
  def add_rsvp(attrs) do
    GenServer.call(__MODULE__, {:add_rsvp, attrs})
  end

  @doc """
  List all RSVPs (shared data).

  Returns `{:ok, rsvps}`.
  """
  @spec list_rsvps() :: {:ok, [Social.Rsvp.t()]}
  def list_rsvps do
    GenServer.call(__MODULE__, :list_rsvps)
  end

  @doc """
  Update an RSVP (e.g., accept or decline).

  Returns `{:ok, rsvp}` or `{:error, changeset | :not_found}`.
  """
  @spec update_rsvp(integer(), map()) ::
          {:ok, Social.Rsvp.t()} | {:error, Ecto.Changeset.t() | :not_found}
  def update_rsvp(rsvp_id, attrs) do
    GenServer.call(__MODULE__, {:update_rsvp, rsvp_id, attrs})
  end

  @doc """
  Detect RSVP from an email using the LLM.

  Returns `{:ok, result}` with detection results or `{:error, reason}`.
  """
  @spec detect_rsvp_from_email(map(), map()) :: {:ok, map()} | {:error, term()}
  def detect_rsvp_from_email(user, message) do
    GenServer.call(__MODULE__, {:detect_rsvp_from_email, user, message})
  end

  @doc """
  Create birthday reminders for contacts whose reminder is due today.

  Returns `{:ok, count}` with the number of reminders created.
  """
  @spec create_birthday_reminders() :: {:ok, integer()}
  def create_birthday_reminders do
    GenServer.call(__MODULE__, :create_birthday_reminders)
  end

  @doc """
  Create LifeAdmin items for RSVPs with deadlines due within the given days.

  Returns `{:ok, count}` with the number of reminders created.
  """
  @spec create_rsvp_deadline_reminders(integer()) :: {:ok, integer()}
  def create_rsvp_deadline_reminders(within_days \\ 7) do
    GenServer.call(__MODULE__, {:create_rsvp_deadline_reminders, within_days})
  end

  @doc """
  Escalate overdue RSVPs by creating urgent LifeAdmin items.

  Returns `{:ok, count}` with the number of escalations created.
  """
  @spec escalate_overdue_rsvps() :: {:ok, integer()}
  def escalate_overdue_rsvps do
    GenServer.call(__MODULE__, :escalate_overdue_rsvps)
  end

  @doc """
  Get event planning suggestions based on guest dietary preferences.

  Returns `{:ok, suggestions}` with dietary notes for guests.
  """
  @spec event_planning_suggestions([integer()]) :: {:ok, [map()]}
  def event_planning_suggestions(guest_contact_ids) do
    GenServer.call(__MODULE__, {:event_planning_suggestions, guest_contact_ids})
  end

  # ── Callbacks ───────────────────────────────────────────────

  @impl true
  def init(_opts) do
    Phoenix.PubSub.subscribe(Nora.PubSub, "email:triaged")
    {:ok, %{}}
  end

  @impl true
  def handle_call({:add_contact, attrs}, _from, state) do
    result = Social.create_contact(attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call(:list_contacts, _from, state) do
    contacts = Social.list_contacts()
    {:reply, {:ok, contacts}, state}
  end

  @impl true
  def handle_call({:get_contact, contact_id}, _from, state) do
    case Social.get_contact(contact_id) do
      nil -> {:reply, {:error, :not_found}, state}
      contact -> {:reply, {:ok, contact}, state}
    end
  end

  @impl true
  def handle_call({:update_contact, contact_id, attrs}, _from, state) do
    case Social.get_contact(contact_id) do
      nil -> {:reply, {:error, :not_found}, state}
      contact -> {:reply, Social.update_contact(contact, attrs), state}
    end
  end

  @impl true
  def handle_call({:delete_contact, contact_id}, _from, state) do
    case Social.get_contact(contact_id) do
      nil -> {:reply, {:error, :not_found}, state}
      contact -> {:reply, Social.delete_contact(contact), state}
    end
  end

  @impl true
  def handle_call({:add_gift, attrs}, _from, state) do
    result = Social.create_gift(attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:gift_history, contact_id}, _from, state) do
    gifts = Social.gifts_for_contact(contact_id)
    {:reply, {:ok, gifts}, state}
  end

  @impl true
  def handle_call({:gift_memory, contact_id}, _from, state) do
    summary = build_gift_memory(contact_id)
    {:reply, {:ok, summary}, state}
  end

  @impl true
  def handle_call({:add_rsvp, attrs}, _from, state) do
    result = Social.create_rsvp(attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call(:list_rsvps, _from, state) do
    rsvps = Social.list_rsvps()
    {:reply, {:ok, rsvps}, state}
  end

  @impl true
  def handle_call({:update_rsvp, rsvp_id, attrs}, _from, state) do
    case Social.get_rsvp(rsvp_id) do
      nil -> {:reply, {:error, :not_found}, state}
      rsvp -> {:reply, Social.update_rsvp(rsvp, attrs), state}
    end
  end

  @impl true
  def handle_call({:detect_rsvp_from_email, user, message}, _from, state) do
    result = do_detect_rsvp(user, message)
    {:reply, result, state}
  end

  @impl true
  def handle_call(:create_birthday_reminders, _from, state) do
    count = do_create_birthday_reminders()
    {:reply, {:ok, count}, state}
  end

  @impl true
  def handle_call({:create_rsvp_deadline_reminders, within_days}, _from, state) do
    count = do_create_rsvp_reminders(within_days)
    {:reply, {:ok, count}, state}
  end

  @impl true
  def handle_call(:escalate_overdue_rsvps, _from, state) do
    count = do_escalate_overdue_rsvps()
    {:reply, {:ok, count}, state}
  end

  @impl true
  def handle_call({:event_planning_suggestions, guest_contact_ids}, _from, state) do
    suggestions = do_event_planning(guest_contact_ids)
    {:reply, {:ok, suggestions}, state}
  end

  @impl true
  def handle_info({:email_triaged, user, message}, state) do
    safe_handle_triaged_email(user, message)
    {:noreply, state}
  end

  # ── Private ────────────────────────────────────────────────

  defp safe_handle_triaged_email(user, message) do
    handle_triaged_email(user, message)
  rescue
    error ->
      Logger.debug("Social Agent: error during email event handling: #{inspect(error)}")
  catch
    :exit, reason ->
      Logger.debug("Social Agent: process exited during email event handling: #{inspect(reason)}")
  end

  defp handle_triaged_email(user, message) do
    if message.tier in @extractable_tiers do
      case do_detect_rsvp(user, message) do
        {:ok, %{is_invitation: true} = result} ->
          Logger.info("RSVP detected from email #{message.id}: #{result.event_name}")

        {:ok, _} ->
          :ok

        {:error, _} ->
          :ok
      end
    end
  end

  defp do_detect_rsvp(user, message) do
    prompt = build_rsvp_detection_prompt(message)

    case LLM.chat(prompt, []) do
      {:ok, response} ->
        result = parse_rsvp_response(response)

        if result.is_invitation do
          create_detected_rsvp(user, message, result)
        end

        {:ok, result}

      {:error, reason} ->
        Logger.warning("Failed to detect RSVP from email: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp build_rsvp_detection_prompt(message) do
    """
    You are analyzing an email to detect if it contains an event invitation or RSVP request.

    From: #{message.from}
    Subject: #{message.subject || "(no subject)"}
    Content: #{message.snippet || "(no content)"}

    Analyze this email and respond in this exact format:
    IS_INVITATION: true or false
    EVENT_NAME: <event name, or "none">
    HOST: <host name, or "none">
    EVENT_DATE: <YYYY-MM-DD, or "none">
    RSVP_DEADLINE: <YYYY-MM-DD, or "none">
    """
  end

  defp parse_rsvp_response(response) do
    lines =
      response
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    %{
      is_invitation: extract_bool(lines, "IS_INVITATION:"),
      event_name: extract_field(lines, "EVENT_NAME:"),
      host: extract_field(lines, "HOST:"),
      event_date: extract_date(lines, "EVENT_DATE:"),
      rsvp_deadline: extract_date(lines, "RSVP_DEADLINE:")
    }
  end

  defp extract_field(lines, prefix) do
    case Enum.find(lines, &String.starts_with?(&1, prefix)) do
      nil -> nil
      line -> line |> String.replace_prefix(prefix, "") |> String.trim()
    end
  end

  defp extract_bool(lines, prefix) do
    case extract_field(lines, prefix) do
      "true" -> true
      _ -> false
    end
  end

  defp extract_date(lines, prefix) do
    case extract_field(lines, prefix) do
      nil -> nil
      "none" -> nil
      date_str -> parse_date(date_str)
    end
  end

  defp parse_date(date_str) do
    case Date.from_iso8601(date_str) do
      {:ok, date} -> date
      _ -> nil
    end
  end

  defp create_detected_rsvp(user, message, result) do
    email_id = source_email_id(message)

    attrs = %{
      user_id: user.id,
      event_name: result.event_name || "Unknown Event",
      host: result.host,
      date: result.event_date,
      deadline: result.rsvp_deadline,
      status: "pending"
    }

    attrs = if email_id, do: Map.put(attrs, :source_email_id, email_id), else: attrs

    case Social.create_rsvp(attrs) do
      {:ok, rsvp} ->
        Logger.info("RSVP created: #{rsvp.event_name}")

      {:error, reason} ->
        Logger.warning("Failed to create RSVP: #{inspect(reason)}")
    end
  end

  defp source_email_id(%Nora.Email.Message{id: id}), do: id
  defp source_email_id(_), do: nil

  defp build_gift_memory(contact_id) do
    contact = Social.get_contact_with_gifts(contact_id)

    if is_nil(contact) do
      "No contact found."
    else
      format_gift_memory(contact, contact_id)
    end
  end

  defp format_gift_memory(contact, contact_id) do
    well_received = Social.well_received_gifts(contact_id)
    all_gifts = Social.gifts_for_contact(contact_id)

    cond do
      all_gifts == [] ->
        "No gift history for #{contact.name}."

      well_received != [] ->
        summaries = Enum.map_join(well_received, "; ", &format_well_received_gift/1)
        "Gift history for #{contact.name}: #{summaries}"

      true ->
        summaries = Enum.map_join(all_gifts, "; ", &format_gift/1)
        "Gift history for #{contact.name}: #{summaries}"
    end
  end

  defp format_well_received_gift(gift) do
    year = if gift.date, do: " (#{gift.date.year})", else: ""
    occasion = if gift.occasion, do: " for #{gift.occasion}", else: ""
    "#{gift.description}#{occasion}#{year}, well received"
  end

  defp format_gift(gift) do
    year = if gift.date, do: " (#{gift.date.year})", else: ""
    "#{gift.description}#{year}"
  end

  defp do_create_birthday_reminders do
    contacts = Social.birthdays_needing_reminder_today()

    Enum.reduce(contacts, 0, fn contact, count ->
      name = Config.assistant_name()
      days = contact.reminder_advance_days

      gift_hint =
        case Social.well_received_gifts(contact.id) do
          [] ->
            ""

          [last | _] ->
            " Last time you gave them #{last.description} and they loved it."
        end

      description =
        "#{name}: #{contact.name}'s birthday is in #{days} days!#{gift_hint}"

      birthday_date = next_birthday(contact.birthday)

      deadline = DateTime.new!(birthday_date, ~T[09:00:00], "Etc/UTC")

      case LifeAdmin.add_item(%{
             source_agent: "social",
             description: description,
             deadline: deadline
           }) do
        {:ok, _} -> count + 1
        _ -> count
      end
    end)
  end

  defp next_birthday(birthday) do
    today = Date.utc_today()
    this_year = Date.new!(today.year, birthday.month, birthday.day)

    if Date.compare(this_year, today) in [:gt, :eq] do
      this_year
    else
      Date.new!(today.year + 1, birthday.month, birthday.day)
    end
  end

  defp do_create_rsvp_reminders(within_days) do
    rsvps = Social.rsvps_due_soon(within_days)

    Enum.reduce(rsvps, 0, fn rsvp, count ->
      deadline = DateTime.new!(rsvp.deadline, ~T[23:59:59], "Etc/UTC")

      case LifeAdmin.add_item(%{
             source_agent: "social",
             description:
               "RSVP deadline approaching: #{rsvp.event_name} — respond by #{rsvp.deadline}",
             deadline: deadline,
             assigned_user_id: rsvp.user_id
           }) do
        {:ok, _} -> count + 1
        _ -> count
      end
    end)
  end

  defp do_escalate_overdue_rsvps do
    overdue = Social.overdue_rsvps()

    Enum.reduce(overdue, 0, fn rsvp, count ->
      case LifeAdmin.add_item(%{
             source_agent: "social",
             description: "OVERDUE RSVP: #{rsvp.event_name} — deadline was #{rsvp.deadline}",
             assigned_user_id: rsvp.user_id,
             escalation_rules: Jason.encode!(%{"level" => "urgent", "reason" => "overdue_rsvp"})
           }) do
        {:ok, _} -> count + 1
        _ -> count
      end
    end)
  end

  defp do_event_planning(guest_contact_ids) do
    guests_with_dietary = Social.guest_dietary_preferences(guest_contact_ids)

    Enum.map(guests_with_dietary, fn contact ->
      %{
        name: contact.name,
        dietary_preferences: contact.dietary_preferences
      }
    end)
  end
end
