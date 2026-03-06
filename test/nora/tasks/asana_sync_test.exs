defmodule Nora.Tasks.AsanaSyncTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Tasks
  alias Nora.Tasks.SyncWorker

  setup :verify_on_exit!

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "upsert_from_asana/2" do
    test "creates a new task from Asana data", %{user: user} do
      asana_task = %{
        "gid" => "asana_123",
        "name" => "Write project proposal",
        "notes" => "Due by end of week",
        "due_on" => "2026-03-10",
        "completed" => false
      }

      {:ok, task} = Tasks.upsert_from_asana(user.id, asana_task)
      assert task.title == "Write project proposal"
      assert task.description == "Due by end of week"
      assert task.external_id == "asana_123"
      assert task.source == :asana
      assert task.due_date == ~D[2026-03-10]
      assert task.status == :pending
      assert task.privacy_tier == :private
      assert task.synced_at != nil
    end

    test "updates existing task on upsert", %{user: user} do
      {:ok, _} =
        Tasks.create_task(%{
          user_id: user.id,
          source: :asana,
          external_id: "asana_456",
          title: "Old title"
        })

      asana_task = %{
        "gid" => "asana_456",
        "name" => "New title",
        "notes" => nil,
        "due_on" => nil,
        "completed" => false
      }

      {:ok, task} = Tasks.upsert_from_asana(user.id, asana_task)
      assert task.title == "New title"
      assert task.external_id == "asana_456"
    end

    test "marks completed tasks", %{user: user} do
      asana_task = %{
        "gid" => "asana_done",
        "name" => "Done task",
        "notes" => nil,
        "due_on" => nil,
        "completed" => true
      }

      {:ok, task} = Tasks.upsert_from_asana(user.id, asana_task)
      assert task.status == :completed
    end
  end

  describe "SyncWorker with Asana" do
    test "syncs Asana tasks for a user", %{user: user} do
      Nora.Tasks.MockAsanaAPI
      |> expect(:list_tasks, fn _token, _opts ->
        {:ok,
         [
           %{
             "gid" => "asana_sync_1",
             "name" => "Synced work task",
             "notes" => "From Asana",
             "due_on" => "2026-03-08",
             "completed" => false
           }
         ]}
      end)

      # Also set up Todoist mock for the same sync run
      Nora.Tasks.MockTodoistAPI
      |> expect(:list_tasks, fn _token, _opts ->
        {:ok, []}
      end)

      :ok =
        SyncWorker.perform(%Oban.Job{
          args: %{"user_id" => user.id}
        })

      tasks = Tasks.list_tasks(user.id, source: :asana)
      assert length(tasks) == 1
      assert hd(tasks).title == "Synced work task"
      assert hd(tasks).source == :asana
      assert hd(tasks).privacy_tier == :private
    end

    test "handles Asana sync failure gracefully", %{user: user} do
      Nora.Tasks.MockAsanaAPI
      |> expect(:list_tasks, fn _token, _opts ->
        {:error, :unauthorized}
      end)

      # The personal task sync also runs
      Nora.Tasks.MockTodoistAPI
      |> expect(:list_tasks, fn _token, _opts ->
        {:ok, []}
      end)

      # Should not crash — returns ok even if Asana fails (logs warning)
      :ok =
        SyncWorker.perform(%Oban.Job{
          args: %{"user_id" => user.id}
        })
    end
  end
end
