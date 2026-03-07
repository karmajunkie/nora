defmodule Nora.Health.MedicationReminderWorker do
  @moduledoc """
  Oban worker that sends medication reminders via SMS.

  Runs periodically (e.g. every hour). Checks all medication records
  that have a `reminder_config` set and sends reminders at the
  configured times.
  """

  use Oban.Worker,
    queue: :health,
    max_attempts: 3

  alias Nora.Channels.SMS
  alias Nora.Config
  alias Nora.Health

  require Logger

  @impl Oban.Worker
  @spec perform(Oban.Job.t()) :: :ok
  def perform(%Oban.Job{}) do
    medications = Health.medications_needing_reminder()

    Enum.each(medications, fn record ->
      send_reminder(record)
    end)

    :ok
  end

  # ── Private ────────────────────────────────────────────

  defp send_reminder(record) do
    user = record.user
    name = Config.assistant_name()
    body = "#{name}: Medication reminder — #{record.description}"

    case SMS.send_message(user.phone_number, body, []) do
      {:ok, _} ->
        Logger.info("Sent medication reminder for record #{record.id}")

      {:error, reason} ->
        Logger.warning(
          "Failed to send medication reminder for record #{record.id}: #{inspect(reason)}"
        )
    end
  end
end
