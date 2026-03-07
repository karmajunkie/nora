defmodule Nora.Email.PollWorker do
  @moduledoc """
  Oban worker that polls Gmail for new emails.

  Runs every 5 minutes per user, fetching new emails since the last
  poll and storing them locally with tier initially unset.
  """

  use Oban.Worker,
    queue: :email,
    max_attempts: 3

  alias Nora.Email.Agent, as: EmailAgent

  require Logger

  @impl Oban.Worker
  @doc "Poll Gmail for new emails for a user."
  @spec perform(Oban.Job.t()) :: :ok | {:error, term()}
  def perform(%Oban.Job{args: %{"user_id" => user_id}}) do
    case EmailAgent.fetch_emails(user_id) do
      {:ok, count} ->
        if count > 0 do
          Logger.info("Polled #{count} new email(s) for user #{user_id}")
        end

        :ok

      {:error, reason} ->
        Logger.warning("Email poll failed for user #{user_id}: #{inspect(reason)}")
        {:error, reason}
    end
  end
end
