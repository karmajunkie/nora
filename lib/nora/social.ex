defmodule Nora.Social do
  @moduledoc """
  Context module for social life management.

  Provides CRUD operations and query helpers for contacts, gifts, and RSVPs.
  Contacts and RSVPs are shared data visible to all household users.
  Gifts default to private privacy tier.
  """

  import Ecto.Query

  alias Nora.Repo
  alias Nora.Social.Contact
  alias Nora.Social.Gift
  alias Nora.Social.Rsvp

  # ── Contacts CRUD ─────────────────────────────────────────

  @doc """
  Create a new contact.
  """
  @spec create_contact(map()) :: {:ok, Contact.t()} | {:error, Ecto.Changeset.t()}
  def create_contact(attrs) do
    %Contact{}
    |> Contact.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Get a contact by ID. Returns nil if not found.
  """
  @spec get_contact(integer()) :: Contact.t() | nil
  def get_contact(id) do
    Repo.get(Contact, id)
  end

  @doc """
  Get a contact by ID, preloading gifts.
  """
  @spec get_contact_with_gifts(integer()) :: Contact.t() | nil
  def get_contact_with_gifts(id) do
    Contact
    |> Repo.get(id)
    |> Repo.preload(:gifts)
  end

  @doc """
  Update an existing contact.
  """
  @spec update_contact(Contact.t(), map()) :: {:ok, Contact.t()} | {:error, Ecto.Changeset.t()}
  def update_contact(%Contact{} = contact, attrs) do
    contact
    |> Contact.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete a contact.
  """
  @spec delete_contact(Contact.t()) :: {:ok, Contact.t()} | {:error, Ecto.Changeset.t()}
  def delete_contact(%Contact{} = contact) do
    Repo.delete(contact)
  end

  # ── Contacts Queries ──────────────────────────────────────

  @doc """
  List all contacts (shared data).
  """
  @spec list_contacts() :: [Contact.t()]
  def list_contacts do
    Contact
    |> order_by([c], asc: c.name)
    |> Repo.all()
  end

  @doc """
  List contacts with upcoming birthdays within the given number of days.

  Returns contacts whose birthday falls within the next `within_days` days,
  accounting for month/day comparison against today's date.
  """
  @spec upcoming_birthdays(integer()) :: [Contact.t()]
  def upcoming_birthdays(within_days \\ 30) do
    today = Date.utc_today()

    Contact
    |> where([c], not is_nil(c.birthday))
    |> Repo.all()
    |> Enum.filter(fn contact ->
      days_until = days_until_next_occurrence(contact.birthday, today)
      days_until >= 0 and days_until <= within_days
    end)
    |> Enum.sort_by(fn contact ->
      days_until_next_occurrence(contact.birthday, today)
    end)
  end

  @doc """
  List contacts whose birthday reminder should fire today.

  A reminder fires when the number of days until the birthday equals
  the contact's configured `reminder_advance_days`.
  """
  @spec birthdays_needing_reminder_today() :: [Contact.t()]
  def birthdays_needing_reminder_today do
    today = Date.utc_today()

    Contact
    |> where([c], not is_nil(c.birthday))
    |> Repo.all()
    |> Enum.filter(fn contact ->
      days_until = days_until_next_occurrence(contact.birthday, today)
      days_until == contact.reminder_advance_days
    end)
  end

  @doc """
  Calculate days until the next occurrence of a recurring date (birthday/anniversary).
  """
  @spec days_until_next_occurrence(Date.t(), Date.t()) :: integer()
  def days_until_next_occurrence(recurring_date, today) do
    this_year_date = Date.new!(today.year, recurring_date.month, recurring_date.day)

    if Date.compare(this_year_date, today) in [:gt, :eq] do
      Date.diff(this_year_date, today)
    else
      next_year_date = Date.new!(today.year + 1, recurring_date.month, recurring_date.day)
      Date.diff(next_year_date, today)
    end
  end

  # ── Gifts CRUD ────────────────────────────────────────────

  @doc """
  Create a new gift record.
  """
  @spec create_gift(map()) :: {:ok, Gift.t()} | {:error, Ecto.Changeset.t()}
  def create_gift(attrs) do
    %Gift{}
    |> Gift.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Get a gift by ID. Returns nil if not found.
  """
  @spec get_gift(integer()) :: Gift.t() | nil
  def get_gift(id) do
    Repo.get(Gift, id)
  end

  @doc """
  Update an existing gift.
  """
  @spec update_gift(Gift.t(), map()) :: {:ok, Gift.t()} | {:error, Ecto.Changeset.t()}
  def update_gift(%Gift{} = gift, attrs) do
    gift
    |> Gift.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete a gift.
  """
  @spec delete_gift(Gift.t()) :: {:ok, Gift.t()} | {:error, Ecto.Changeset.t()}
  def delete_gift(%Gift{} = gift) do
    Repo.delete(gift)
  end

  # ── Gifts Queries ─────────────────────────────────────────

  @doc """
  List all gifts for a contact, ordered by most recent first.
  """
  @spec gifts_for_contact(integer()) :: [Gift.t()]
  def gifts_for_contact(contact_id) do
    Gift
    |> where([g], g.contact_id == ^contact_id)
    |> order_by([g], desc: g.date, desc: g.inserted_at)
    |> Repo.all()
  end

  @doc """
  Get gift history summary for a contact.

  Returns well-received gifts for a contact, useful for suggesting
  future gift ideas.
  """
  @spec well_received_gifts(integer()) :: [Gift.t()]
  def well_received_gifts(contact_id) do
    Gift
    |> where([g], g.contact_id == ^contact_id and g.well_received == true)
    |> order_by([g], desc: g.date)
    |> Repo.all()
  end

  # ── RSVPs CRUD ────────────────────────────────────────────

  @doc """
  Create a new RSVP.
  """
  @spec create_rsvp(map()) :: {:ok, Rsvp.t()} | {:error, Ecto.Changeset.t()}
  def create_rsvp(attrs) do
    %Rsvp{}
    |> Rsvp.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Get an RSVP by ID. Returns nil if not found.
  """
  @spec get_rsvp(integer()) :: Rsvp.t() | nil
  def get_rsvp(id) do
    Repo.get(Rsvp, id)
  end

  @doc """
  Update an existing RSVP.
  """
  @spec update_rsvp(Rsvp.t(), map()) :: {:ok, Rsvp.t()} | {:error, Ecto.Changeset.t()}
  def update_rsvp(%Rsvp{} = rsvp, attrs) do
    rsvp
    |> Rsvp.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete an RSVP.
  """
  @spec delete_rsvp(Rsvp.t()) :: {:ok, Rsvp.t()} | {:error, Ecto.Changeset.t()}
  def delete_rsvp(%Rsvp{} = rsvp) do
    Repo.delete(rsvp)
  end

  # ── RSVPs Queries ─────────────────────────────────────────

  @doc """
  List all RSVPs (shared data), ordered by event date.
  """
  @spec list_rsvps() :: [Rsvp.t()]
  def list_rsvps do
    Rsvp
    |> order_by([r], asc: r.date, asc: r.inserted_at)
    |> Repo.all()
  end

  @doc """
  List pending RSVPs (those not yet accepted or declined).
  """
  @spec pending_rsvps() :: [Rsvp.t()]
  def pending_rsvps do
    Rsvp
    |> where([r], r.status == "pending")
    |> order_by([r], asc: r.deadline, asc: r.date)
    |> Repo.all()
  end

  @doc """
  List overdue RSVPs — pending RSVPs whose deadline has passed.
  """
  @spec overdue_rsvps() :: [Rsvp.t()]
  def overdue_rsvps do
    today = Date.utc_today()

    Rsvp
    |> where([r], r.status == "pending")
    |> where([r], not is_nil(r.deadline))
    |> where([r], r.deadline < ^today)
    |> order_by([r], asc: r.deadline)
    |> Repo.all()
  end

  @doc """
  List RSVPs with deadlines coming up within the given number of days.
  """
  @spec rsvps_due_soon(integer()) :: [Rsvp.t()]
  def rsvps_due_soon(within_days) do
    today = Date.utc_today()
    cutoff = Date.add(today, within_days)

    Rsvp
    |> where([r], r.status == "pending")
    |> where([r], not is_nil(r.deadline))
    |> where([r], r.deadline >= ^today and r.deadline <= ^cutoff)
    |> order_by([r], asc: r.deadline)
    |> Repo.all()
  end

  @doc """
  Get dietary preferences for a list of contact IDs.

  Useful for event planning — returns contacts with non-nil dietary preferences.
  """
  @spec guest_dietary_preferences([integer()]) :: [Contact.t()]
  def guest_dietary_preferences(contact_ids) when is_list(contact_ids) do
    Contact
    |> where([c], c.id in ^contact_ids)
    |> where([c], not is_nil(c.dietary_preferences))
    |> Repo.all()
  end
end
