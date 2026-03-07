defmodule Nora.Health do
  @moduledoc """
  Context module for health and wellness management.

  Provides CRUD operations and query helpers for health records including
  appointments, medications, and preventive care schedules.
  """

  import Ecto.Query

  alias Nora.Health.Record
  alias Nora.Repo

  # ── CRUD ────────────────────────────────────────────────

  @doc """
  Create a new health record.
  """
  @spec create_record(map()) :: {:ok, Record.t()} | {:error, Ecto.Changeset.t()}
  def create_record(attrs) do
    %Record{}
    |> Record.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Get a health record by ID. Returns nil if not found.
  """
  @spec get_record(integer()) :: Record.t() | nil
  def get_record(id) do
    Repo.get(Record, id)
  end

  @doc """
  Update an existing health record.
  """
  @spec update_record(Record.t(), map()) :: {:ok, Record.t()} | {:error, Ecto.Changeset.t()}
  def update_record(%Record{} = record, attrs) do
    record
    |> Record.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete a health record.
  """
  @spec delete_record(Record.t()) :: {:ok, Record.t()} | {:error, Ecto.Changeset.t()}
  def delete_record(%Record{} = record) do
    Repo.delete(record)
  end

  # ── Queries ─────────────────────────────────────────────

  @doc """
  List all health records for a user.
  """
  @spec list_records(integer()) :: [Record.t()]
  def list_records(user_id) do
    Record
    |> where([r], r.user_id == ^user_id)
    |> order_by([r], asc: r.next_date)
    |> Repo.all()
  end

  @doc """
  List health records filtered by record type for a user.
  """
  @spec list_records_by_type(integer(), String.t()) :: [Record.t()]
  def list_records_by_type(user_id, record_type) do
    Record
    |> where([r], r.user_id == ^user_id and r.record_type == ^record_type)
    |> order_by([r], asc: r.next_date)
    |> Repo.all()
  end

  @doc """
  List records due for preventive care nudges.

  Returns records where `next_date` is within the given number of days
  from today (inclusive). Only returns preventive and appointment types.
  """
  @spec records_due_soon(integer()) :: [Record.t()]
  def records_due_soon(within_days) do
    today = Date.utc_today()
    cutoff = Date.add(today, within_days)

    Record
    |> where([r], r.record_type in ["preventive", "appointment"])
    |> where([r], not is_nil(r.next_date))
    |> where([r], r.next_date >= ^today and r.next_date <= ^cutoff)
    |> order_by([r], asc: r.next_date)
    |> Repo.all()
    |> Repo.preload(:user)
  end

  @doc """
  List medication records that need reminders sent today.

  Returns medication records with a configured reminder_config.
  """
  @spec medications_needing_reminder() :: [Record.t()]
  def medications_needing_reminder do
    Record
    |> where([r], r.record_type == "medication")
    |> where([r], not is_nil(r.reminder_config))
    |> Repo.all()
    |> Repo.preload(:user)
  end

  @doc """
  List records needing prescription refill based on cycle length.

  Returns medication records where `next_date` is within the given
  number of days from today.
  """
  @spec refills_due_soon(integer()) :: [Record.t()]
  def refills_due_soon(within_days) do
    today = Date.utc_today()
    cutoff = Date.add(today, within_days)

    Record
    |> where([r], r.record_type == "medication")
    |> where([r], not is_nil(r.next_date))
    |> where([r], r.next_date >= ^today and r.next_date <= ^cutoff)
    |> order_by([r], asc: r.next_date)
    |> Repo.all()
    |> Repo.preload(:user)
  end

  @doc """
  Advance a record's dates after completion.

  Sets `last_date` to `next_date` and computes a new `next_date`
  using `frequency_days`. If `frequency_days` is nil, only sets
  `last_date` and clears `next_date`.
  """
  @spec advance_dates(Record.t()) :: {:ok, Record.t()} | {:error, Ecto.Changeset.t()}
  def advance_dates(%Record{} = record) do
    new_last = record.next_date || Date.utc_today()

    new_next =
      if record.frequency_days do
        Date.add(new_last, record.frequency_days)
      end

    update_record(record, %{last_date: new_last, next_date: new_next})
  end
end
