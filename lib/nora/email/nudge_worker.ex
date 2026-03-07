defmodule Nora.Email.NudgeWorker do
  @moduledoc """
  Oban worker that checks for email threads awaiting a reply
  and sends SMS nudges after the configured threshold (default: 3 days).

  Runs periodically per user and only nudges threads that haven't
  already been nudged.
  """

  use Oban.Worker,
    queue: :email,
    max_attempts: 3

  alias Nora.Accounts
  alias Nora.Channels.SMS
  alias Nora.Config
  alias Nora.Email

  require Logger

  @nudge_threshold_days 3

  @impl Oban.Worker
  @doc "Check for stale threads and send nudge SMS for a user."
  @spec perform(Oban.Job.t()) :: :ok
  def perform(%Oban.Job{args: %{"user_id" => user_id}}) do
    threshold = DateTime.add(DateTime.utc_now(:second), -@nudge_threshold_days, :day)

    stale_messages =
      Email.threads_awaiting_reply(user_id,
        older_than: threshold,
        not_nudged: true
      )

    if stale_messages != [] do
      user = Accounts.get_user!(user_id)

      Enum.each(stale_messages, fn message ->
        send_nudge(user, message)
      end)
    end

    :ok
  end

  # ── Private ────────────────────────────────────────────────

  defp send_nudge(user, message) do
    subject = message.subject || "(no subject)"
    recipient = message.to || "unknown"
    name = Config.assistant_name()

    body =
      "#{name}: Still no reply from #{recipient} about \"#{subject}\" " <>
        "— want me to add a follow-up task?"

    case SMS.send_message(user.phone_number, body, []) do
      {:ok, _} ->
        Email.update_message(message, %{nudge_sent_at: DateTime.utc_now(:second)})
        :ok

      {:error, reason} ->
        Logger.warning("Failed to send nudge SMS for message #{message.id}: #{inspect(reason)}")
    end
  end
end
