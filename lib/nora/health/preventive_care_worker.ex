defmodule Nora.Health.PreventiveCareWorker do
  @moduledoc """
  Oban worker that checks for preventive care and appointments due soon
  and sends reminder nudges via SMS.

  Runs daily. Records with `next_date` within 30 days receive a nudge.
  Also creates LifeAdmin items for upcoming appointments and preventive care.
  """

  use Oban.Worker,
    queue: :health,
    max_attempts: 3

  alias Nora.Channels.SMS
  alias Nora.Config
  alias Nora.Health
  alias Nora.LifeAdmin

  require Logger

  @nudge_window_days 30

  @impl Oban.Worker
  @spec perform(Oban.Job.t()) :: :ok
  def perform(%Oban.Job{}) do
    records = Health.records_due_soon(@nudge_window_days)

    Enum.each(records, fn record ->
      send_nudge(record)
      ensure_life_admin_item(record)
    end)

    :ok
  end

  # ── Private ────────────────────────────────────────────

  defp send_nudge(record) do
    user = record.user
    days_until = Date.diff(record.next_date, Date.utc_today())
    name = Config.assistant_name()

    body = build_nudge_message(name, record, days_until)

    case SMS.send_message(user.phone_number, body, []) do
      {:ok, _} ->
        Logger.info("Sent preventive care nudge for record #{record.id}")

      {:error, reason} ->
        Logger.warning(
          "Failed to send preventive care nudge for record #{record.id}: #{inspect(reason)}"
        )
    end
  end

  defp build_nudge_message(name, record, days_until) do
    time_text =
      cond do
        days_until <= 0 -> "is due today"
        days_until == 1 -> "is due tomorrow"
        true -> "is due in #{days_until} days"
      end

    provider_text =
      if record.provider do
        " with #{record.provider}"
      else
        ""
      end

    "#{name}: #{record.description}#{provider_text} #{time_text}."
  end

  defp ensure_life_admin_item(record) do
    deadline =
      record.next_date
      |> DateTime.new!(~T[09:00:00], "Etc/UTC")

    LifeAdmin.add_item(%{
      source_agent: "health",
      description: "#{record.description} (#{record.record_type})",
      deadline: deadline,
      assigned_user_id: record.user_id
    })
  end
end
