defmodule Nora.Approval.ExpirationWorker do
  @moduledoc """
  Oban worker that expires stale approval requests.

  Runs every 15 minutes to find pending approvals whose `expires_at` timestamp
  has passed, sets their status to `:expired`, and optionally notifies the user.
  """

  use Oban.Worker,
    queue: :approvals,
    max_attempts: 3

  import Ecto.Query

  alias Nora.Accounts
  alias Nora.Approval.Approval
  alias Nora.Channels.SMS
  alias Nora.Config
  alias Nora.Repo

  require Logger

  @impl Oban.Worker
  @doc "Expire all pending approvals past their `expires_at` timestamp."
  @spec perform(Oban.Job.t()) :: :ok
  def perform(%Oban.Job{}) do
    now = DateTime.utc_now()

    expired_approvals =
      Approval
      |> where([a], a.status == :pending and a.expires_at <= ^now)
      |> Repo.all()

    Enum.each(expired_approvals, &expire_approval/1)

    :ok
  end

  defp expire_approval(approval) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    {:ok, updated} =
      approval
      |> Approval.changeset(%{status: :expired, responded_at: now})
      |> Repo.update()

    send_expiration_notification(updated)
  end

  defp send_expiration_notification(approval) do
    user = Accounts.get_user!(approval.user_id)
    name = Config.assistant_name()

    body =
      "#{name}: Your approval for #{approval.agent} #{approval.action_type} has expired."

    case SMS.send_message(user.phone_number, body) do
      {:ok, _} -> :ok
      {:error, reason} -> Logger.error("Failed to send expiration SMS: #{inspect(reason)}")
    end
  end
end
