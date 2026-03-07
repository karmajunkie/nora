defmodule Nora.LifeAdminTest do
  use Nora.DataCase

  import Nora.AccountsFixtures

  alias Nora.LifeAdmin
  alias Nora.LifeAdmin.Item

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  # ── add_item/1 ──────────────────────────────────────────

  describe "add_item/1" do
    test "creates an item with valid attrs" do
      attrs = %{
        source_agent: "email",
        description: "Reply to school permission slip"
      }

      assert {:ok, %Item{} = item} = LifeAdmin.add_item(attrs)
      assert item.source_agent == "email"
      assert item.description == "Reply to school permission slip"
      assert item.status == "pending"
    end

    test "creates an item with deadline and assigned user", %{user: user} do
      deadline = DateTime.add(DateTime.utc_now(:second), 3, :day)

      attrs = %{
        source_agent: "finance",
        description: "Pay electric bill",
        deadline: deadline,
        assigned_user_id: user.id
      }

      assert {:ok, %Item{} = item} = LifeAdmin.add_item(attrs)
      assert item.assigned_user_id == user.id
      assert item.deadline == deadline
    end

    test "fails without required fields" do
      assert {:error, changeset} = LifeAdmin.add_item(%{})
      refute changeset.valid?
    end

    test "fails with invalid status" do
      attrs = %{
        source_agent: "email",
        description: "Test",
        status: "invalid"
      }

      assert {:error, changeset} = LifeAdmin.add_item(attrs)
      assert errors_on(changeset).status != []
    end
  end

  # ── get_item/1 ──────────────────────────────────────────

  describe "get_item/1" do
    test "returns an item by ID" do
      {:ok, item} =
        LifeAdmin.add_item(%{source_agent: "email", description: "Test item"})

      assert fetched = LifeAdmin.get_item(item.id)
      assert fetched.id == item.id
    end

    test "returns nil for missing ID" do
      assert LifeAdmin.get_item(-1) == nil
    end
  end

  # ── update_item/2 ───────────────────────────────────────

  describe "update_item/2" do
    test "updates an item", %{user: user} do
      {:ok, item} =
        LifeAdmin.add_item(%{source_agent: "email", description: "Test"})

      assert {:ok, updated} =
               LifeAdmin.update_item(item, %{
                 assigned_user_id: user.id,
                 status: "in_progress"
               })

      assert updated.assigned_user_id == user.id
      assert updated.status == "in_progress"
    end
  end

  # ── delete_item/1 ───────────────────────────────────────

  describe "delete_item/1" do
    test "deletes an item" do
      {:ok, item} =
        LifeAdmin.add_item(%{source_agent: "email", description: "Test"})

      assert {:ok, _} = LifeAdmin.delete_item(item)
      assert LifeAdmin.get_item(item.id) == nil
    end
  end

  # ── complete_item/1 ─────────────────────────────────────

  describe "complete_item/1" do
    test "marks item as completed with timestamp" do
      {:ok, item} =
        LifeAdmin.add_item(%{source_agent: "email", description: "Test"})

      assert {:ok, completed} = LifeAdmin.complete_item(item)
      assert completed.status == "completed"
      assert completed.completed_at != nil
    end

    test "completed items no longer appear in active items" do
      {:ok, item} =
        LifeAdmin.add_item(%{source_agent: "email", description: "Test"})

      LifeAdmin.complete_item(item)

      assert LifeAdmin.list_active_items() == []
    end
  end

  # ── list_active_items/1 ─────────────────────────────────

  describe "list_active_items/1" do
    test "returns pending and in_progress items" do
      LifeAdmin.add_item(%{source_agent: "email", description: "Pending"})

      LifeAdmin.add_item(%{
        source_agent: "family",
        description: "In progress",
        status: "in_progress"
      })

      LifeAdmin.add_item(%{
        source_agent: "social",
        description: "Done",
        status: "completed"
      })

      items = LifeAdmin.list_active_items()
      assert length(items) == 2
    end

    test "filters by assigned_user_id", %{user: user} do
      LifeAdmin.add_item(%{
        source_agent: "email",
        description: "Assigned",
        assigned_user_id: user.id
      })

      LifeAdmin.add_item(%{source_agent: "email", description: "Unassigned"})

      items = LifeAdmin.list_active_items(assigned_user_id: user.id)
      assert length(items) == 1
      assert hd(items).description == "Assigned"
    end
  end

  # ── items_needing_nudge/0 ───────────────────────────────

  describe "items_needing_nudge/0" do
    test "returns items with deadline and assigned user", %{user: user} do
      deadline = DateTime.add(DateTime.utc_now(:second), 2, :day)

      LifeAdmin.add_item(%{
        source_agent: "email",
        description: "With deadline",
        deadline: deadline,
        assigned_user_id: user.id
      })

      # No deadline — should not appear
      LifeAdmin.add_item(%{
        source_agent: "email",
        description: "No deadline",
        assigned_user_id: user.id
      })

      # No user — should not appear
      LifeAdmin.add_item(%{
        source_agent: "email",
        description: "No user",
        deadline: deadline
      })

      items = LifeAdmin.items_needing_nudge()
      assert length(items) == 1
      assert hd(items).description == "With deadline"
    end

    test "excludes completed items", %{user: user} do
      deadline = DateTime.add(DateTime.utc_now(:second), 2, :day)

      {:ok, item} =
        LifeAdmin.add_item(%{
          source_agent: "email",
          description: "Completed",
          deadline: deadline,
          assigned_user_id: user.id
        })

      LifeAdmin.complete_item(item)

      assert LifeAdmin.items_needing_nudge() == []
    end
  end

  # ── expire_overdue_items/0 ──────────────────────────────

  describe "expire_overdue_items/0" do
    test "expires pending items past their deadline" do
      past_deadline = DateTime.add(DateTime.utc_now(:second), -1, :day)

      {:ok, item} =
        LifeAdmin.add_item(%{
          source_agent: "email",
          description: "Overdue",
          deadline: past_deadline
        })

      assert {1, nil} = LifeAdmin.expire_overdue_items()
      assert LifeAdmin.get_item(item.id).status == "expired"
    end

    test "does not expire in_progress items" do
      past_deadline = DateTime.add(DateTime.utc_now(:second), -1, :day)

      {:ok, item} =
        LifeAdmin.add_item(%{
          source_agent: "email",
          description: "In progress overdue",
          deadline: past_deadline,
          status: "in_progress"
        })

      LifeAdmin.expire_overdue_items()
      assert LifeAdmin.get_item(item.id).status == "in_progress"
    end

    test "does not expire items without deadline" do
      {:ok, item} =
        LifeAdmin.add_item(%{source_agent: "email", description: "No deadline"})

      LifeAdmin.expire_overdue_items()
      assert LifeAdmin.get_item(item.id).status == "pending"
    end
  end

  # ── Any agent can add items ─────────────────────────────

  describe "any agent integration" do
    test "items can be added by different agents" do
      agents = ["email", "finance", "social", "health", "family", "calendar"]

      Enum.each(agents, fn agent ->
        assert {:ok, %Item{}} =
                 LifeAdmin.add_item(%{
                   source_agent: agent,
                   description: "Item from #{agent}"
                 })
      end)

      assert length(LifeAdmin.list_all_items()) == length(agents)
    end
  end
end
