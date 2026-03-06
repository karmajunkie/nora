defmodule Nora.Tasks.AgentTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Tasks
  alias Nora.Tasks.Agent, as: TaskAgent

  setup :verify_on_exit!

  setup do
    user = user_fixture()

    agent_pid = Process.whereis(Nora.Tasks.Agent)
    manager_pid = Process.whereis(Nora.Approval.Manager)

    Mox.allow(Nora.LLM.MockProvider, self(), agent_pid)
    Mox.allow(Nora.Channels.MockSMS, self(), agent_pid)
    Mox.allow(Nora.Tasks.MockTodoistAPI, self(), agent_pid)
    Mox.allow(Nora.Channels.MockSMS, self(), manager_pid)
    Mox.allow(Nora.LLM.MockProvider, self(), manager_pid)

    {:ok, user: user}
  end

  describe "list_tasks/2" do
    test "returns tasks for a user via the agent", %{user: user} do
      {:ok, _} = create_task(user, title: "Agent task")

      {:ok, tasks} = TaskAgent.list_tasks(user.id)
      assert length(tasks) == 1
      assert hd(tasks).title == "Agent task"
    end

    test "returns empty list when no tasks", %{user: user} do
      {:ok, tasks} = TaskAgent.list_tasks(user.id)
      assert tasks == []
    end
  end

  describe "due_today_urgent/1" do
    test "returns priority tasks due today", %{user: user} do
      today = Date.utc_today()
      {:ok, _} = create_task(user, title: "Urgent today", priority: 1, due_date: today)
      {:ok, _} = create_task(user, title: "Normal today", priority: 4, due_date: today)

      {:ok, tasks} = TaskAgent.due_today_urgent(user.id)
      assert length(tasks) == 1
      assert hd(tasks).title == "Urgent today"
    end
  end

  describe "classify_task/1" do
    test "classifies personal task via LLM" do
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts -> {:ok, "personal"} end)

      {:ok, classification} = TaskAgent.classify_task("Buy groceries for dinner")
      assert classification == :personal
    end

    test "classifies work task via LLM" do
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts -> {:ok, "work"} end)

      {:ok, classification} = TaskAgent.classify_task("Review Q3 budget spreadsheet")
      assert classification == :work
    end

    test "defaults to personal on LLM failure" do
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts -> {:error, :timeout} end)

      {:ok, classification} = TaskAgent.classify_task("Some task")
      assert classification == :personal
    end
  end

  describe "propose_create_task/2" do
    test "creates approval for personal task routed to todoist", %{user: user} do
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts -> {:ok, "personal"} end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, body, _opts ->
        assert body =~ "create_task"
        {:ok, %{sid: "SM123"}}
      end)

      {:ok, approval} = TaskAgent.propose_create_task(user.id, %{"title" => "Buy milk"})
      assert approval.status == :pending
      assert approval.agent == "tasks"
      assert approval.action_type == "create_task"
      assert approval.payload["source"] == "todoist"
      assert approval.payload["classification"] == "personal"
    end

    test "creates approval for work task routed to asana", %{user: user} do
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts -> {:ok, "work"} end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts ->
        {:ok, %{sid: "SM123"}}
      end)

      {:ok, approval} =
        TaskAgent.propose_create_task(user.id, %{"title" => "Review Q3 budget"})

      assert approval.payload["source"] == "asana"
      assert approval.payload["classification"] == "work"
    end
  end

  # ── Helpers ──────────────────────────────────────────────

  defp create_task(user, opts) do
    attrs = %{
      user_id: user.id,
      source: Keyword.get(opts, :source, :todoist),
      title: Keyword.get(opts, :title, "Test task"),
      priority: Keyword.get(opts, :priority, 4),
      due_date: Keyword.get(opts, :due_date),
      status: Keyword.get(opts, :status, :pending)
    }

    Tasks.create_task(attrs)
  end
end
