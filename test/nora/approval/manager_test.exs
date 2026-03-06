defmodule Nora.Approval.ManagerTest do
  use Nora.DataCase

  import Mox

  alias Nora.Approval.Manager

  setup :verify_on_exit!

  setup do
    # Allow the named GenServer process to use mocks defined in the test process
    manager_pid = Process.whereis(Nora.Approval.Manager)
    Mox.allow(Nora.Channels.MockSMS, self(), manager_pid)

    user = Nora.AccountsFixtures.user_fixture()
    %{user: user}
  end

  describe "request_approval/5" do
    test "creates an approval record with status :pending", %{user: user} do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM123"}} end)

      {:ok, approval} =
        Manager.request_approval(
          "calendar",
          user.id,
          "create_event",
          %{title: "Dentist", start_time: "2026-03-10T10:00:00Z"},
          fn _payload -> {:ok, :done} end
        )

      assert approval.status == :pending
      assert approval.agent == "calendar"
      assert approval.action_type == "create_event"
      assert approval.user_id == user.id
      assert approval.payload == %{title: "Dentist", start_time: "2026-03-10T10:00:00Z"}
      assert approval.expires_at != nil
    end

    test "sends an SMS to the user with numbered options", %{user: user} do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn to, body, _opts ->
        assert to == user.phone_number
        assert body =~ "1"
        assert body =~ "Approve"
        assert body =~ "3"
        assert body =~ "Cancel"
        {:ok, %{sid: "SM123"}}
      end)

      {:ok, _approval} =
        Manager.request_approval(
          "calendar",
          user.id,
          "create_event",
          %{title: "Dentist"},
          fn _payload -> {:ok, :done} end
        )
    end

    test "sets expires_at based on approval_timeout config", %{user: user} do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM123"}} end)

      before = DateTime.utc_now()

      {:ok, approval} =
        Manager.request_approval(
          "calendar",
          user.id,
          "create_event",
          %{title: "Dentist"},
          fn _payload -> {:ok, :done} end
        )

      timeout = Nora.Config.approval_timeout()
      # Allow 2 seconds of tolerance for test execution time
      expected_min = DateTime.add(before, timeout - 2, :second)

      assert DateTime.compare(approval.expires_at, expected_min) in [:eq, :gt]
    end

    test "returns error when SMS sending fails", %{user: user} do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:error, :sms_failed} end)

      result =
        Manager.request_approval(
          "calendar",
          user.id,
          "create_event",
          %{title: "Dentist"},
          fn _payload -> {:ok, :done} end
        )

      assert {:error, :sms_failed} = result
    end
  end

  describe "handle_response/2" do
    setup %{user: user} do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM123"}} end)

      callback_test_pid = self()

      {:ok, approval} =
        Manager.request_approval(
          "calendar",
          user.id,
          "create_event",
          %{title: "Dentist"},
          fn payload ->
            send(callback_test_pid, {:callback_executed, payload})
            {:ok, :done}
          end
        )

      %{approval: approval}
    end

    test "reply '1' approves and executes callback", %{approval: approval} do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, body, _opts ->
        assert body =~ "Approved"
        {:ok, %{sid: "SM456"}}
      end)

      assert {:ok, updated} = Manager.handle_response(approval.id, "1")
      assert updated.status == :approved
      assert updated.responded_at != nil

      assert_receive {:callback_executed, payload}
      assert payload["title"] == "Dentist"
    end

    test "reply '3' rejects and sends acknowledgment", %{approval: approval} do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, body, _opts ->
        assert body =~ "Cancelled"
        {:ok, %{sid: "SM456"}}
      end)

      assert {:ok, updated} = Manager.handle_response(approval.id, "3")
      assert updated.status == :rejected
      assert updated.responded_at != nil
    end

    test "returns error for invalid response", %{approval: approval} do
      assert {:error, :invalid_response} = Manager.handle_response(approval.id, "99")
    end

    test "returns error for non-existent approval" do
      assert {:error, :not_found} = Manager.handle_response(-1, "1")
    end

    test "returns error when approval is not pending", %{approval: approval} do
      # First reject it
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM456"}} end)

      {:ok, _} = Manager.handle_response(approval.id, "3")

      # Try to approve the already-rejected approval
      assert {:error, :not_pending} = Manager.handle_response(approval.id, "1")
    end
  end

  describe "pending_for_user/1" do
    test "returns only pending approvals for the given user", %{user: user} do
      Nora.Channels.MockSMS
      |> expect(:send_message, 2, fn _to, _body, _opts -> {:ok, %{sid: "SM123"}} end)

      {:ok, approval1} =
        Manager.request_approval(
          "calendar",
          user.id,
          "create_event",
          %{title: "Event 1"},
          fn _payload -> {:ok, :done} end
        )

      {:ok, _approval2} =
        Manager.request_approval(
          "tasks",
          user.id,
          "create_task",
          %{title: "Task 1"},
          fn _payload -> {:ok, :done} end
        )

      # Approve the first one
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM456"}} end)

      Manager.handle_response(approval1.id, "1")

      pending = Manager.pending_for_user(user.id)
      assert length(pending) == 1
      assert hd(pending).action_type == "create_task"
    end

    test "returns empty list when no pending approvals", %{user: user} do
      assert Manager.pending_for_user(user.id) == []
    end

    test "does not return approvals for other users", %{user: user} do
      other_user = Nora.AccountsFixtures.user_fixture()

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM123"}} end)

      {:ok, _} =
        Manager.request_approval(
          "calendar",
          other_user.id,
          "create_event",
          %{title: "Other user event"},
          fn _payload -> {:ok, :done} end
        )

      assert Manager.pending_for_user(user.id) == []
    end
  end

  describe "state transitions" do
    test "pending -> approved", %{user: user} do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM123"}} end)

      {:ok, approval} =
        Manager.request_approval("calendar", user.id, "create_event", %{}, fn _ ->
          {:ok, :done}
        end)

      assert approval.status == :pending

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM456"}} end)

      {:ok, updated} = Manager.handle_response(approval.id, "1")
      assert updated.status == :approved
    end

    test "pending -> rejected", %{user: user} do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM123"}} end)

      {:ok, approval} =
        Manager.request_approval("calendar", user.id, "create_event", %{}, fn _ ->
          {:ok, :done}
        end)

      assert approval.status == :pending

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM456"}} end)

      {:ok, updated} = Manager.handle_response(approval.id, "3")
      assert updated.status == :rejected
    end
  end
end
