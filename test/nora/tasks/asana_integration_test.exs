defmodule Nora.Tasks.AsanaIntegrationTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Approval.Manager, as: ApprovalManager
  alias Nora.Tasks
  alias Nora.Tasks.Agent, as: TaskAgent

  setup :verify_on_exit!
  setup :set_mox_global

  setup do
    user = user_fixture()
    partner = user_fixture()

    {:ok, user: user, partner: partner}
  end

  describe "creating a work task routes to Asana" do
    test "propose_create_task classifies work and routes to asana", %{user: user} do
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts -> {:ok, "work"} end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, body, _opts ->
        assert body =~ "create_task"
        {:ok, %{sid: "SM123"}}
      end)

      {:ok, approval} =
        TaskAgent.propose_create_task(user.id, %{"title" => "Review Q3 budget spreadsheet"})

      assert approval.payload["source"] == "asana"
      assert approval.payload["classification"] == "work"
    end

    test "approved work task calls AsanaAPI and stores locally", %{user: user} do
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts -> {:ok, "work"} end)

      Nora.Tasks.MockAsanaAPI
      |> expect(:create_task, fn _token, params ->
        assert params["name"] == "Prepare quarterly report"
        {:ok, %{"gid" => "asana_task_123", "name" => "Prepare quarterly report"}}
      end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts ->
        {:ok, %{sid: "SM_approval"}}
      end)

      # Also expect confirmation SMS on approval
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, body, _opts ->
        assert body =~ "Approved"
        {:ok, %{sid: "SM_confirm"}}
      end)

      {:ok, approval} =
        TaskAgent.propose_create_task(user.id, %{
          "title" => "Prepare quarterly report",
          "priority" => 2
        })

      # Simulate user approving
      {:ok, _} = ApprovalManager.handle_response(approval.id, "1")

      # Verify task was created locally
      tasks = Tasks.list_tasks(user.id, source: :asana)
      assert length(tasks) == 1
      task = hd(tasks)
      assert task.title == "Prepare quarterly report"
      assert task.source == :asana
      assert task.external_id == "asana_task_123"
      assert task.privacy_tier == :private
    end
  end

  describe "delegate_task/3" do
    test "sends approval SMS to the target user", %{user: user, partner: partner} do
      {:ok, task} =
        Tasks.create_task(%{
          user_id: user.id,
          source: :todoist,
          title: "Pick up Jake from school",
          priority: 2
        })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn to, body, _opts ->
        assert to == partner.phone_number
        assert body =~ "delegate_task"
        assert body =~ "Pick up Jake from school"
        {:ok, %{sid: "SM_delegate"}}
      end)

      {:ok, approval} = TaskAgent.delegate_task(user.id, task.id, partner.id)
      assert approval.status == :pending
      assert approval.user_id == partner.id
      assert approval.action_type == "delegate_task"
      assert approval.payload["title"] == "Pick up Jake from school"
      assert approval.payload["delegator_id"] == user.id
    end

    test "returns error when task not found", %{user: user, partner: partner} do
      {:error, :task_not_found} = TaskAgent.delegate_task(user.id, -1, partner.id)
    end
  end

  describe "who_is_handling/1" do
    test "returns correct ownership information", %{user: user} do
      {:ok, task} =
        Tasks.create_task(%{
          user_id: user.id,
          source: :todoist,
          title: "Buy groceries",
          priority: 3
        })

      {:ok, info} = TaskAgent.who_is_handling(task.id)
      assert info.owner_id == user.id
      assert info.assignee_id == nil
      assert info.delegator_id == nil
    end

    test "returns assignee and delegator when delegated", %{user: user, partner: partner} do
      {:ok, task} =
        Tasks.create_task(%{
          user_id: user.id,
          source: :todoist,
          title: "Pick up dry cleaning",
          priority: 3,
          assigned_to: partner.id,
          delegated_by: user.id
        })

      {:ok, info} = TaskAgent.who_is_handling(task.id)
      assert info.owner_id == user.id
      assert info.assignee_id == partner.id
      assert info.delegator_id == user.id
    end

    test "returns error for unknown task" do
      {:error, :task_not_found} = TaskAgent.who_is_handling(-1)
    end
  end

  describe "work task privacy" do
    test "work tasks (Asana) are private by default", %{user: user} do
      {:ok, task} =
        Tasks.create_task(%{
          user_id: user.id,
          source: :asana,
          title: "Review Q3 budget",
          priority: 2
        })

      assert task.privacy_tier == :private
    end

    test "work tasks are not visible to other users via privacy-filtered listing", %{
      user: user,
      partner: partner
    } do
      {:ok, _} =
        Tasks.create_task(%{
          user_id: user.id,
          source: :asana,
          title: "Private work task",
          privacy_tier: :private
        })

      {:ok, _} =
        Tasks.create_task(%{
          user_id: user.id,
          source: :todoist,
          title: "Shared personal task",
          privacy_tier: :shared
        })

      # Partner should not see user's private tasks
      partner_visible = Tasks.list_visible_tasks(user.id, partner.id)
      titles = Enum.map(partner_visible, & &1.title)
      refute "Private work task" in titles
      assert "Shared personal task" in titles
    end
  end
end
