defmodule Nora.Approval.ApprovalTest do
  use Nora.DataCase

  alias Nora.Approval.Approval

  import Nora.AccountsFixtures

  describe "changeset/2" do
    setup do
      user = user_fixture()
      %{user: user}
    end

    test "valid changeset with all required fields", %{user: user} do
      attrs = %{
        user_id: user.id,
        agent: "calendar",
        action_type: "create_event",
        payload: %{"title" => "Dentist", "date" => "2026-03-10"},
        status: :pending
      }

      changeset = Approval.changeset(%Approval{}, attrs)
      assert changeset.valid?
    end

    test "valid changeset with optional fields", %{user: user} do
      delegate = user_fixture()

      attrs = %{
        user_id: user.id,
        agent: "tasks",
        action_type: "create_task",
        payload: %{"title" => "Buy groceries"},
        status: :delegated,
        delegated_to: delegate.id,
        responded_at: DateTime.utc_now(:second),
        expires_at: DateTime.utc_now(:second) |> DateTime.add(28_800)
      }

      changeset = Approval.changeset(%Approval{}, attrs)
      assert changeset.valid?
    end

    test "requires user_id" do
      attrs = %{agent: "calendar", action_type: "create", payload: %{}, status: :pending}
      changeset = Approval.changeset(%Approval{}, attrs)
      assert %{user_id: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires agent", %{user: user} do
      attrs = %{user_id: user.id, action_type: "create", payload: %{}, status: :pending}
      changeset = Approval.changeset(%Approval{}, attrs)
      assert %{agent: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires action_type", %{user: user} do
      attrs = %{user_id: user.id, agent: "calendar", payload: %{}, status: :pending}
      changeset = Approval.changeset(%Approval{}, attrs)
      assert %{action_type: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires payload", %{user: user} do
      attrs = %{user_id: user.id, agent: "calendar", action_type: "create", status: :pending}
      changeset = Approval.changeset(%Approval{}, attrs)
      assert %{payload: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires status", %{user: user} do
      attrs = %{user_id: user.id, agent: "calendar", action_type: "create", payload: %{}}
      changeset = Approval.changeset(%Approval{}, attrs)
      assert %{status: ["can't be blank"]} = errors_on(changeset)
    end

    test "rejects invalid status value", %{user: user} do
      attrs = %{
        user_id: user.id,
        agent: "calendar",
        action_type: "create",
        payload: %{},
        status: :invalid_status
      }

      changeset = Approval.changeset(%Approval{}, attrs)
      assert %{status: ["is invalid"]} = errors_on(changeset)
    end

    test "accepts all valid status values", %{user: user} do
      for status <- [:pending, :approved, :modified, :rejected, :delegated, :expired] do
        attrs = %{
          user_id: user.id,
          agent: "calendar",
          action_type: "create",
          payload: %{},
          status: status
        }

        changeset = Approval.changeset(%Approval{}, attrs)
        assert changeset.valid?, "expected status #{status} to be valid"
      end
    end
  end

  describe "persistence" do
    setup do
      user = user_fixture()
      %{user: user}
    end

    test "inserts an approval with valid data", %{user: user} do
      attrs = %{
        user_id: user.id,
        agent: "calendar",
        action_type: "create_event",
        payload: %{"title" => "Team meeting", "time" => "10:00"},
        status: :pending,
        expires_at: DateTime.utc_now(:second) |> DateTime.add(28_800)
      }

      assert {:ok, approval} =
               %Approval{}
               |> Approval.changeset(attrs)
               |> Repo.insert()

      assert approval.user_id == user.id
      assert approval.agent == "calendar"
      assert approval.action_type == "create_event"
      assert approval.payload == %{"title" => "Team meeting", "time" => "10:00"}
      assert approval.status == :pending
    end

    test "enforces foreign key constraint on user_id" do
      attrs = %{
        user_id: -1,
        agent: "calendar",
        action_type: "create",
        payload: %{},
        status: :pending
      }

      assert_raise Ecto.ConstraintError, fn ->
        %Approval{}
        |> Approval.changeset(attrs)
        |> Repo.insert!()
      end
    end

    test "enforces foreign key constraint on delegated_to", %{user: user} do
      attrs = %{
        user_id: user.id,
        agent: "calendar",
        action_type: "create",
        payload: %{},
        status: :delegated,
        delegated_to: -1
      }

      assert_raise Ecto.ConstraintError, fn ->
        %Approval{}
        |> Approval.changeset(attrs)
        |> Repo.insert!()
      end
    end

    test "preloads user association", %{user: user} do
      {:ok, approval} =
        %Approval{}
        |> Approval.changeset(%{
          user_id: user.id,
          agent: "tasks",
          action_type: "create_task",
          payload: %{"title" => "Walk the dog"},
          status: :pending
        })
        |> Repo.insert()

      approval = Repo.preload(approval, :user)
      assert approval.user.id == user.id
    end

    test "preloads delegate association", %{user: user} do
      delegate = user_fixture()

      {:ok, approval} =
        %Approval{}
        |> Approval.changeset(%{
          user_id: user.id,
          agent: "tasks",
          action_type: "create_task",
          payload: %{"title" => "Walk the dog"},
          status: :delegated,
          delegated_to: delegate.id
        })
        |> Repo.insert()

      approval = Repo.preload(approval, :delegate)
      assert approval.delegate.id == delegate.id
    end
  end
end
