defmodule Nora.Intelligence.NudgeWorkerTest do
  use Nora.DataCase
  use Oban.Testing, repo: Nora.Repo

  import Mox

  alias Nora.Intelligence.NudgeWorker
  alias Nora.LifeAdmin
  alias Nora.Preferences

  setup :verify_on_exit!

  setup do
    user = Nora.AccountsFixtures.user_fixture()
    %{user: user}
  end

  describe "perform/1" do
    test "generates nudges from seasonal context and preferences", %{user: user} do
      # Create a preference that could trigger a nudge
      {:ok, _} =
        Preferences.create_preference(%{
          user_id: user.id,
          category: "health",
          key: "annual_checkup",
          value: "Schedules annual health checkup",
          confidence: 0.7,
          source: "pattern"
        })

      llm_response =
        Jason.encode!([
          %{
            "description" => "Time to schedule your annual health checkup",
            "source_agent" => "health"
          }
        ])

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok, llm_response}
      end)

      assert :ok = perform_job(NudgeWorker, %{"user_id" => user.id})

      items = LifeAdmin.list_active_items(assigned_user_id: user.id)
      assert length(items) == 1
      item = hd(items)
      assert item.description =~ "annual health checkup"
      assert item.source_agent == "health"
    end

    test "skips when no preferences exist", %{user: user} do
      assert :ok = perform_job(NudgeWorker, %{"user_id" => user.id})

      items = LifeAdmin.list_active_items(assigned_user_id: user.id)
      assert items == []
    end

    test "handles LLM errors gracefully", %{user: user} do
      {:ok, _} =
        Preferences.create_preference(%{
          user_id: user.id,
          category: "meals",
          key: "weekly_groceries",
          value: "Shops for groceries weekly",
          confidence: 0.6,
          source: "learned"
        })

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:error, :timeout}
      end)

      assert :ok = perform_job(NudgeWorker, %{"user_id" => user.id})

      items = LifeAdmin.list_active_items(assigned_user_id: user.id)
      assert items == []
    end
  end
end
