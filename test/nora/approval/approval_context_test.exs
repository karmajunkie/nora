defmodule Nora.ApprovalTest do
  use Nora.DataCase

  import Nora.AccountsFixtures

  alias Nora.Approval
  alias Nora.Approval.Approval, as: ApprovalSchema

  setup do
    user = user_fixture()
    %{user: user}
  end

  defp create_approval(user, attrs \\ %{}) do
    default = %{
      user_id: user.id,
      agent: "calendar",
      action_type: "create_event",
      payload: %{"title" => "Test Event"},
      status: :pending,
      expires_at: DateTime.add(DateTime.utc_now(), 28_800, :second) |> DateTime.truncate(:second)
    }

    {:ok, approval} =
      %ApprovalSchema{}
      |> ApprovalSchema.changeset(Map.merge(default, attrs))
      |> Repo.insert()

    approval
  end

  describe "list_approvals/2" do
    test "returns all approvals for a user", %{user: user} do
      _a1 = create_approval(user, %{status: :pending})
      _a2 = create_approval(user, %{status: :approved})
      _a3 = create_approval(user, %{status: :rejected})

      approvals = Approval.list_approvals(user.id)
      assert length(approvals) == 3
    end

    test "filters by status", %{user: user} do
      _a1 = create_approval(user, %{status: :pending})
      _a2 = create_approval(user, %{status: :approved})

      approvals = Approval.list_approvals(user.id, status: :pending)
      assert length(approvals) == 1
      assert hd(approvals).status == :pending
    end

    test "filters by agent", %{user: user} do
      _a1 = create_approval(user, %{agent: "calendar"})
      _a2 = create_approval(user, %{agent: "tasks"})

      approvals = Approval.list_approvals(user.id, agent: "calendar")
      assert length(approvals) == 1
      assert hd(approvals).agent == "calendar"
    end

    test "does not return other users' approvals", %{user: user} do
      other_user = user_fixture()
      _a1 = create_approval(user)
      _a2 = create_approval(other_user)

      approvals = Approval.list_approvals(user.id)
      assert length(approvals) == 1
    end

    test "orders by most recent first", %{user: user} do
      a1 = create_approval(user, %{action_type: "first"})
      a2 = create_approval(user, %{action_type: "second"})

      approvals = Approval.list_approvals(user.id)
      ids = Enum.map(approvals, & &1.id)
      # Most recent (highest ID) first
      assert ids == [a2.id, a1.id]
    end
  end

  describe "pending_for_user/1" do
    test "returns only pending approvals", %{user: user} do
      _a1 = create_approval(user, %{status: :pending})
      _a2 = create_approval(user, %{status: :approved})

      approvals = Approval.pending_for_user(user.id)
      assert length(approvals) == 1
      assert hd(approvals).status == :pending
    end
  end
end
