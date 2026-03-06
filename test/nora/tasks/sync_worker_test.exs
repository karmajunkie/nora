defmodule Nora.Tasks.SyncWorkerTest do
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

  describe "perform/1" do
    test "syncs tasks from both services into local cache", %{user: user} do
      todoist_tasks = [
        %{
          "id" => "t1",
          "content" => "Task One",
          "description" => "First task",
          "priority" => 4,
          "due" => %{"date" => "2026-03-07"},
          "is_completed" => false
        },
        %{
          "id" => "t2",
          "content" => "Task Two",
          "description" => "",
          "priority" => 1,
          "due" => nil,
          "is_completed" => false
        }
      ]

      Nora.Tasks.MockTodoistAPI
      |> expect(:list_tasks, fn _token, _opts -> {:ok, todoist_tasks} end)

      Nora.Tasks.MockAsanaAPI
      |> expect(:list_tasks, fn _token, _opts -> {:ok, []} end)

      job = %Oban.Job{args: %{"user_id" => user.id}}
      assert :ok = SyncWorker.perform(job)

      tasks = Tasks.list_tasks(user.id)
      assert length(tasks) == 2
      titles = Enum.map(tasks, & &1.title)
      assert "Task One" in titles
      assert "Task Two" in titles
    end

    test "updates existing tasks on re-sync", %{user: user} do
      {:ok, _} =
        Tasks.create_task(%{
          user_id: user.id,
          source: :todoist,
          external_id: "t1",
          title: "Old Title",
          priority: 4
        })

      Nora.Tasks.MockTodoistAPI
      |> expect(:list_tasks, fn _token, _opts ->
        {:ok,
         [
           %{
             "id" => "t1",
             "content" => "Updated Title",
             "description" => nil,
             "priority" => 3,
             "due" => nil,
             "is_completed" => false
           }
         ]}
      end)

      Nora.Tasks.MockAsanaAPI
      |> expect(:list_tasks, fn _token, _opts -> {:ok, []} end)

      job = %Oban.Job{args: %{"user_id" => user.id}}
      assert :ok = SyncWorker.perform(job)

      task = Tasks.get_task_by_external_id("t1", :todoist)
      assert task.title == "Updated Title"
    end

    test "continues syncing when one service fails", %{user: user} do
      Nora.Tasks.MockTodoistAPI
      |> expect(:list_tasks, fn _token, _opts -> {:error, :api_down} end)

      Nora.Tasks.MockAsanaAPI
      |> expect(:list_tasks, fn _token, _opts -> {:ok, []} end)

      job = %Oban.Job{args: %{"user_id" => user.id}}
      assert :ok = SyncWorker.perform(job)
    end
  end
end
