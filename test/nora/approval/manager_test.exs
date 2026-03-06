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

    test "freetext response triggers modification", %{approval: approval} do
      # Any non-standard reply (not 1/2/3/4) is treated as a freetext modification
      Nora.Channels.MockSMS
      |> expect(:send_message, 2, fn _to, _body, _opts -> {:ok, %{sid: "SM456"}} end)

      assert {:ok, updated} = Manager.handle_response(approval.id, "99")
      assert updated.status == :modified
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

  describe "handle_response/2 delegation" do
    setup %{user: user} do
      partner = Nora.AccountsFixtures.user_fixture()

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

      %{approval: approval, partner: partner}
    end

    test "reply '4' delegates to another household member", %{
      approval: approval,
      partner: partner
    } do
      # Expect SMS sent to the partner
      Nora.Channels.MockSMS
      |> expect(:send_message, fn to, body, _opts ->
        assert to == partner.phone_number
        assert body =~ "Approve"
        {:ok, %{sid: "SM456"}}
      end)

      assert {:ok, updated} = Manager.handle_response(approval.id, "4")
      assert updated.status == :delegated
      assert updated.delegated_to == partner.id
    end

    test "delegation creates a new pending approval for the partner", %{
      approval: approval,
      partner: partner
    } do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM456"}} end)

      {:ok, _delegated} = Manager.handle_response(approval.id, "4")

      pending = Manager.pending_for_user(partner.id)
      assert length(pending) == 1

      new_approval = hd(pending)
      assert new_approval.agent == "calendar"
      assert new_approval.action_type == "create_event"
      assert new_approval.payload == %{"title" => "Dentist"}
    end

    test "returns error when no other household member exists", %{
      approval: approval
    } do
      # Remove the partner we created in setup so only the original user remains
      import Ecto.Query

      original_user_id = approval.user_id

      Nora.Repo.delete_all(from(u in Nora.Accounts.User, where: u.id != ^original_user_id))

      assert {:error, :no_delegate_available} = Manager.handle_response(approval.id, "4")
    end
  end

  describe "handle_response/2 modification" do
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

    test "reply '2' triggers modification flow", %{approval: approval, user: user} do
      # Expect: 1) modification acknowledgment SMS, 2) new approval SMS
      Nora.Channels.MockSMS
      |> expect(:send_message, 2, fn to, body, _opts ->
        assert to == user.phone_number
        assert body =~ "modify" or body =~ "Approve"
        {:ok, %{sid: "SM456"}}
      end)

      assert {:ok, updated} = Manager.handle_response(approval.id, "2")
      assert updated.status == :modified
    end

    test "freetext reply triggers modification with user's text", %{
      approval: approval,
      user: user
    } do
      # Expect: 1) modification acknowledgment with text, 2) new approval SMS
      Nora.Channels.MockSMS
      |> expect(:send_message, 2, fn to, _body, _opts ->
        assert to == user.phone_number
        {:ok, %{sid: "SM456"}}
      end)

      assert {:ok, updated} = Manager.handle_response(approval.id, "Change time to 3pm")
      assert updated.status == :modified
    end

    test "modification creates a new pending approval with updated payload", %{
      approval: approval,
      user: user
    } do
      # Expect: 1) modification acknowledgment, 2) new approval SMS
      Nora.Channels.MockSMS
      |> expect(:send_message, 2, fn _to, _body, _opts -> {:ok, %{sid: "SM456"}} end)

      {:ok, _modified} = Manager.handle_response(approval.id, "Change time to 3pm")

      pending = Manager.pending_for_user(user.id)
      assert length(pending) == 1

      new_approval = hd(pending)
      assert new_approval.id != approval.id
      assert new_approval.agent == "calendar"
      assert new_approval.payload["modification_request"] == "Change time to 3pm"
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

    test "pending -> delegated", %{user: user} do
      _partner = Nora.AccountsFixtures.user_fixture()

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM123"}} end)

      {:ok, approval} =
        Manager.request_approval("calendar", user.id, "create_event", %{}, fn _ ->
          {:ok, :done}
        end)

      assert approval.status == :pending

      # Delegation sends 1 SMS (new approval to partner)
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM456"}} end)

      {:ok, updated} = Manager.handle_response(approval.id, "4")
      assert updated.status == :delegated
    end

    test "pending -> modified", %{user: user} do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM123"}} end)

      {:ok, approval} =
        Manager.request_approval("calendar", user.id, "create_event", %{}, fn _ ->
          {:ok, :done}
        end)

      assert approval.status == :pending

      # Modification sends 2 SMS (acknowledgment + new approval)
      Nora.Channels.MockSMS
      |> expect(:send_message, 2, fn _to, _body, _opts -> {:ok, %{sid: "SM456"}} end)

      {:ok, updated} = Manager.handle_response(approval.id, "2")
      assert updated.status == :modified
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
