defmodule Nora.Approval.ExpirationWorkerTest do
  use Nora.DataCase

  import Mox

  alias Nora.Approval.Approval
  alias Nora.Approval.ExpirationWorker
  alias Nora.Approval.Manager

  setup :verify_on_exit!

  setup do
    manager_pid = Process.whereis(Nora.Approval.Manager)
    Mox.allow(Nora.Channels.MockSMS, self(), manager_pid)

    user = Nora.AccountsFixtures.user_fixture()
    %{user: user}
  end

  describe "perform/1" do
    test "expires approvals past their expires_at time", %{user: user} do
      # Create an approval that has already expired
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM123"}} end)

      {:ok, approval} =
        Manager.request_approval(
          "calendar",
          user.id,
          "create_event",
          %{title: "Dentist"},
          fn _payload -> {:ok, :done} end
        )

      # Manually set expires_at to the past
      approval
      |> Approval.changeset(%{expires_at: DateTime.add(DateTime.utc_now(), -3600, :second)})
      |> Repo.update!()

      # Expect notification SMS for expiration
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, body, _opts ->
        assert body =~ "expired"
        {:ok, %{sid: "SM789"}}
      end)

      # Run the worker
      assert :ok = ExpirationWorker.perform(%Oban.Job{})

      # Verify status changed
      updated = Repo.get!(Approval, approval.id)
      assert updated.status == :expired
    end

    test "does not expire approvals that have not reached expires_at", %{user: user} do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM123"}} end)

      {:ok, approval} =
        Manager.request_approval(
          "calendar",
          user.id,
          "create_event",
          %{title: "Dentist"},
          fn _payload -> {:ok, :done} end
        )

      # Run the worker — nothing should happen
      assert :ok = ExpirationWorker.perform(%Oban.Job{})

      # Verify status is still pending
      updated = Repo.get!(Approval, approval.id)
      assert updated.status == :pending
    end

    test "does not expire already-resolved approvals", %{user: user} do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM123"}} end)

      {:ok, approval} =
        Manager.request_approval(
          "calendar",
          user.id,
          "create_event",
          %{title: "Dentist"},
          fn _payload -> {:ok, :done} end
        )

      # Approve it first
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM456"}} end)

      {:ok, _} = Manager.handle_response(approval.id, "1")

      # Set expires_at to past (shouldn't matter since it's already approved)
      Repo.get!(Approval, approval.id)
      |> Approval.changeset(%{expires_at: DateTime.add(DateTime.utc_now(), -3600, :second)})
      |> Repo.update!()

      # Run the worker — nothing should expire
      assert :ok = ExpirationWorker.perform(%Oban.Job{})

      # Status should still be approved
      updated = Repo.get!(Approval, approval.id)
      assert updated.status == :approved
    end
  end
end
