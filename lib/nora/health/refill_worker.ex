defmodule Nora.Health.RefillWorker do
  @moduledoc """
  Oban worker that checks for prescription refills due soon
  and sends reminders via SMS.

  Runs daily. Medication records with `next_date` within 14 days
  receive a refill reminder. Also creates LifeAdmin items for tracking.
  """

  use Oban.Worker,
    queue: :health,
    max_attempts: 3

  alias Nora.Channels.SMS
  alias Nora.Config
  alias Nora.Health
  alias Nora.LifeAdmin

  require Logger

  @refill_window_days 14

  @impl Oban.Worker
  @spec perform(Oban.Job.t()) :: :ok
  def perform(%Oban.Job{}) do
    refills = Health.refills_due_soon(@refill_window_days)

    Enum.each(refills, fn record ->
      send_refill_reminder(record)
      ensure_life_admin_item(record)
    end)

    :ok
  end

  # ── Private ────────────────────────────────────────────

  defp send_refill_reminder(record) do
    user = record.user
    days_until = Date.diff(record.next_date, Date.utc_today())
    name = Config.assistant_name()

    body =
      "#{name}: Prescription refill needed — #{record.description} " <>
        "(due in #{days_until} days)"

    case SMS.send_message(user.phone_number, body, []) do
      {:ok, _} ->
        Logger.info("Sent refill reminder for record #{record.id}")

      {:error, reason} ->
        Logger.warning(
          "Failed to send refill reminder for record #{record.id}: #{inspect(reason)}"
        )
    end
  end

  defp ensure_life_admin_item(record) do
    deadline =
      record.next_date
      |> DateTime.new!(~T[09:00:00], "Etc/UTC")

    LifeAdmin.add_item(%{
      source_agent: "health",
      description: "Refill #{record.description}",
      deadline: deadline,
      assigned_user_id: record.user_id
    })
  end
end
