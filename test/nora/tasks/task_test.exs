defmodule Nora.Tasks.TaskTest do
  use Nora.DataCase

  alias Nora.Tasks
  alias Nora.Tasks.Task

  import Nora.AccountsFixtures

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "Task schema" do
    test "changeset validates required fields" do
      changeset = Task.changeset(%Task{}, %{})
      refute changeset.valid?
      assert "can't be blank" in errors_on(changeset).user_id
      assert "can't be blank" in errors_on(changeset).source
      assert "can't be blank" in errors_on(changeset).title
    end

    test "changeset accepts valid attributes", %{user: user} do
      changeset =
        Task.changeset(%Task{}, %{
          user_id: user.id,
          source: :todoist,
          title: "Buy groceries"
        })

      assert changeset.valid?
    end

    test "changeset validates priority range" do
      changeset = Task.changeset(%Task{}, %{priority: 0})
      assert "must be greater than or equal to 1" in errors_on(changeset).priority

      changeset = Task.changeset(%Task{}, %{priority: 5})
      assert "must be less than or equal to 4" in errors_on(changeset).priority
    end

    test "changeset defaults priority to 4", %{user: user} do
      {:ok, task} =
        Tasks.create_task(%{
          user_id: user.id,
          source: :todoist,
          title: "Default priority task"
        })

      assert task.priority == 4
    end

    test "changeset defaults status to pending", %{user: user} do
      {:ok, task} =
        Tasks.create_task(%{
          user_id: user.id,
          source: :todoist,
          title: "New task"
        })

      assert task.status == :pending
    end

    test "changeset defaults privacy_tier to private", %{user: user} do
      {:ok, task} =
        Tasks.create_task(%{
          user_id: user.id,
          source: :todoist,
          title: "Private task"
        })

      assert task.privacy_tier == :private
    end
  end

  describe "Tasks context" do
    test "create_task/1 creates a task", %{user: user} do
      {:ok, task} =
        Tasks.create_task(%{
          user_id: user.id,
          source: :todoist,
          title: "Buy milk",
          priority: 2,
          due_date: ~D[2026-03-07]
        })

      assert task.title == "Buy milk"
      assert task.source == :todoist
      assert task.priority == 2
      assert task.due_date == ~D[2026-03-07]
    end

    test "create_task/1 rejects invalid data" do
      assert {:error, changeset} = Tasks.create_task(%{})
      refute changeset.valid?
    end

    test "get_task/1 returns a task by id", %{user: user} do
      {:ok, task} = create_task(user)
      found = Tasks.get_task(task.id)
      assert found.id == task.id
    end

    test "get_task/1 returns nil for unknown id" do
      assert Tasks.get_task(-1) == nil
    end

    test "update_task/2 updates a task", %{user: user} do
      {:ok, task} = create_task(user)
      {:ok, updated} = Tasks.update_task(task, %{title: "Updated title"})
      assert updated.title == "Updated title"
    end

    test "delete_task/1 deletes a task", %{user: user} do
      {:ok, task} = create_task(user)
      {:ok, _} = Tasks.delete_task(task)
      assert Tasks.get_task(task.id) == nil
    end

    test "list_tasks/2 returns tasks for a user", %{user: user} do
      {:ok, _} = create_task(user, title: "Task A")
      {:ok, _} = create_task(user, title: "Task B")
      other = user_fixture()
      {:ok, _} = create_task(other, title: "Other task")

      tasks = Tasks.list_tasks(user.id)
      assert length(tasks) == 2
      titles = Enum.map(tasks, & &1.title)
      assert "Task A" in titles
      assert "Task B" in titles
    end

    test "list_tasks/2 filters by status", %{user: user} do
      {:ok, _} = create_task(user, title: "Pending", status: :pending)
      {:ok, _} = create_task(user, title: "Done", status: :completed)

      tasks = Tasks.list_tasks(user.id, status: :pending)
      assert length(tasks) == 1
      assert hd(tasks).title == "Pending"
    end

    test "list_tasks/2 filters by source", %{user: user} do
      {:ok, _} = create_task(user, title: "Todoist task", source: :todoist)
      {:ok, _} = create_task(user, title: "Asana task", source: :asana)

      tasks = Tasks.list_tasks(user.id, source: :todoist)
      assert length(tasks) == 1
      assert hd(tasks).title == "Todoist task"
    end

    test "get_task_by_external_id/2 finds task", %{user: user} do
      {:ok, task} = create_task(user, external_id: "ext_123", source: :todoist)
      found = Tasks.get_task_by_external_id("ext_123", :todoist)
      assert found.id == task.id
    end

    test "get_task_by_external_id/2 returns nil for unknown", %{user: _user} do
      assert Tasks.get_task_by_external_id("unknown", :todoist) == nil
    end
  end

  describe "due_today_urgent/2" do
    test "returns high-priority tasks due today", %{user: user} do
      today = Date.utc_today()
      {:ok, _} = create_task(user, title: "Urgent", priority: 1, due_date: today)
      {:ok, _} = create_task(user, title: "High", priority: 2, due_date: today)
      {:ok, _} = create_task(user, title: "Normal", priority: 4, due_date: today)
      {:ok, _} = create_task(user, title: "Tomorrow", priority: 1, due_date: Date.add(today, 1))

      tasks = Tasks.due_today_urgent(user.id, today)
      assert length(tasks) == 2
      titles = Enum.map(tasks, & &1.title)
      assert "Urgent" in titles
      assert "High" in titles
    end

    test "excludes completed tasks", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        create_task(user, title: "Done", priority: 1, due_date: today, status: :completed)

      tasks = Tasks.due_today_urgent(user.id, today)
      assert tasks == []
    end
  end

  describe "upsert_from_todoist/2" do
    test "creates a new task from Todoist data", %{user: user} do
      todoist_task = %{
        "id" => "todoist_456",
        "content" => "Review PR",
        "description" => "Check the latest changes",
        "priority" => 4,
        "due" => %{"date" => "2026-03-07"},
        "is_completed" => false
      }

      {:ok, task} = Tasks.upsert_from_todoist(user.id, todoist_task)
      assert task.title == "Review PR"
      assert task.external_id == "todoist_456"
      assert task.source == :todoist
      # Inverted priority: Todoist 4 (urgent) becomes our 1
      assert task.priority == 1
      assert task.due_date == ~D[2026-03-07]
      assert task.status == :pending
    end

    test "updates existing task on upsert", %{user: user} do
      {:ok, _} =
        create_task(user, external_id: "todoist_789", source: :todoist, title: "Old title")

      todoist_task = %{
        "id" => "todoist_789",
        "content" => "New title",
        "description" => nil,
        "priority" => 1,
        "due" => nil,
        "is_completed" => false
      }

      {:ok, task} = Tasks.upsert_from_todoist(user.id, todoist_task)
      assert task.title == "New title"
      assert task.external_id == "todoist_789"
    end

    test "marks completed tasks", %{user: user} do
      todoist_task = %{
        "id" => "todoist_done",
        "content" => "Done task",
        "description" => nil,
        "priority" => 1,
        "due" => nil,
        "is_completed" => true
      }

      {:ok, task} = Tasks.upsert_from_todoist(user.id, todoist_task)
      assert task.status == :completed
    end
  end

  # ── Helpers ──────────────────────────────────────────────

  defp create_task(user, opts \\ []) do
    attrs = %{
      user_id: user.id,
      source: Keyword.get(opts, :source, :todoist),
      title: Keyword.get(opts, :title, "Test task"),
      external_id: Keyword.get(opts, :external_id),
      priority: Keyword.get(opts, :priority, 4),
      due_date: Keyword.get(opts, :due_date),
      status: Keyword.get(opts, :status, :pending)
    }

    Tasks.create_task(attrs)
  end
end
