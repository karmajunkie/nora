defmodule Nora.Services.BriefingTest do
  @moduledoc false

  use Nora.DataCase
  use Oban.Testing, repo: Nora.Repo

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Calendar
  alias Nora.Email
  alias Nora.Family
  alias Nora.Meals
  alias Nora.Services.Briefing
  alias Nora.Tasks

  setup :verify_on_exit!

  setup do
    user = user_fixture(%{briefing_time: "07:00", timezone: "America/New_York"})
    %{user: user}
  end

  describe "perform/1" do
    test "sends a briefing SMS with all sections", %{user: user} do
      # Set up calendar event for today
      today = Date.utc_today()
      start_dt = DateTime.new!(today, ~T[14:00:00], "Etc/UTC")
      end_dt = DateTime.new!(today, ~T[15:00:00], "Etc/UTC")

      {:ok, _event} =
        Calendar.create_event(%{
          user_id: user.id,
          title: "Team Standup",
          start_time: start_dt,
          end_time: end_dt,
          google_id: "gcal_#{System.unique_integer([:positive])}"
        })

      # Set up an urgent task due today
      {:ok, _task} =
        Tasks.create_task(%{
          user_id: user.id,
          title: "Submit report",
          priority: 1,
          due_date: today,
          source: :todoist,
          status: :pending
        })

      # Set up a Tier 2 email highlight
      {:ok, _email} =
        Email.create_message(%{
          user_id: user.id,
          gmail_id: "gmail_briefing_#{System.unique_integer([:positive])}",
          from: "boss@company.com",
          subject: "Q4 Planning",
          snippet: "Let's discuss Q4 goals",
          tier: :"2"
        })

      # Set up tonight's dinner
      {:ok, _meal} =
        Meals.create_meal(%{
          user_id: user.id,
          date: today,
          meal_type: "dinner",
          recipe_name: "Grilled Salmon"
        })

      # Set up a family member with an activity today
      {:ok, member} =
        Family.create_member(%{
          user_id: user.id,
          name: "Emma",
          relationship: "child"
        })

      day_name = today |> Date.day_of_week() |> day_of_week_name()

      {:ok, _activity} =
        Family.create_activity(%{
          member_id: member.id,
          name: "Soccer Practice",
          day_of_week: day_name,
          start_time: ~T[16:00:00],
          end_time: ~T[17:30:00],
          location: "City Park"
        })

      # Mock LLM to generate briefing text
      Nora.LLM.MockProvider
      |> expect(:chat, fn prompt, _opts ->
        assert prompt =~ "Team Standup"
        assert prompt =~ "Submit report"
        assert prompt =~ "Q4 Planning"
        assert prompt =~ "Grilled Salmon"
        assert prompt =~ "Soccer Practice"

        {:ok,
         "Good morning! Here's your day:\n" <>
           "Calendar: Team Standup at 2pm\n" <>
           "Tasks: Submit report (urgent)\n" <>
           "Email: Q4 Planning from boss\n" <>
           "Dinner: Grilled Salmon\n" <>
           "Family: Emma has Soccer Practice at 4pm"}
      end)

      # Mock SMS send
      Nora.Channels.MockSMS
      |> expect(:send_message, fn to, body, _opts ->
        assert to == user.phone_number
        assert body =~ "Team Standup"
        assert String.length(body) <= 1600
        {:ok, %{sid: "briefing_sid"}}
      end)

      assert :ok = perform_job(Briefing, %{"user_id" => user.id})
    end

    test "each user gets their own personalized briefing", %{user: user1} do
      user2 = user_fixture(%{briefing_time: "08:00", timezone: "US/Pacific"})
      today = Date.utc_today()

      # User 1 has a task
      {:ok, _task} =
        Tasks.create_task(%{
          user_id: user1.id,
          title: "User1 task",
          priority: 1,
          due_date: today,
          source: :todoist,
          status: :pending
        })

      # User 2 has a different task
      {:ok, _task} =
        Tasks.create_task(%{
          user_id: user2.id,
          title: "User2 task",
          priority: 2,
          due_date: today,
          source: :asana,
          status: :pending
        })

      # User 1's briefing should mention their task
      Nora.LLM.MockProvider
      |> expect(:chat, fn prompt, _opts ->
        assert prompt =~ "User1 task"
        refute prompt =~ "User2 task"
        {:ok, "Your briefing: User1 task due today"}
      end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn to, _body, _opts ->
        assert to == user1.phone_number
        {:ok, %{sid: "sid1"}}
      end)

      assert :ok = perform_job(Briefing, %{"user_id" => user1.id})

      # User 2's briefing should mention their task
      Nora.LLM.MockProvider
      |> expect(:chat, fn prompt, _opts ->
        assert prompt =~ "User2 task"
        refute prompt =~ "User1 task"
        {:ok, "Your briefing: User2 task due today"}
      end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn to, _body, _opts ->
        assert to == user2.phone_number
        {:ok, %{sid: "sid2"}}
      end)

      assert :ok = perform_job(Briefing, %{"user_id" => user2.id})
    end

    test "shared items appear in both users' briefings", %{user: user1} do
      user2 = user_fixture()
      today = Date.utc_today()

      # Shared dinner (meals are shared data)
      {:ok, _meal} =
        Meals.create_meal(%{
          user_id: user1.id,
          date: today,
          meal_type: "dinner",
          recipe_name: "Tacos"
        })

      # Shared family member
      {:ok, member} =
        Family.create_member(%{
          user_id: user1.id,
          name: "Jake",
          relationship: "child"
        })

      day_name = today |> Date.day_of_week() |> day_of_week_name()

      {:ok, _activity} =
        Family.create_activity(%{
          member_id: member.id,
          name: "Baseball",
          day_of_week: day_name,
          start_time: ~T[15:00:00],
          end_time: ~T[16:30:00]
        })

      # Both users should see shared items
      Nora.LLM.MockProvider
      |> expect(:chat, fn prompt, _opts ->
        assert prompt =~ "Tacos"
        assert prompt =~ "Baseball"
        {:ok, "Briefing: Tacos for dinner, Jake has Baseball"}
      end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts ->
        {:ok, %{sid: "sid1"}}
      end)

      assert :ok = perform_job(Briefing, %{"user_id" => user1.id})

      Nora.LLM.MockProvider
      |> expect(:chat, fn prompt, _opts ->
        assert prompt =~ "Tacos"
        assert prompt =~ "Baseball"
        {:ok, "Briefing: Tacos for dinner, Jake has Baseball"}
      end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts ->
        {:ok, %{sid: "sid2"}}
      end)

      assert :ok = perform_job(Briefing, %{"user_id" => user2.id})
    end

    test "conflict warnings are included when detected", %{user: user} do
      today = Date.utc_today()
      day_name = today |> Date.day_of_week() |> day_of_week_name()

      # Two family members with overlapping activities
      {:ok, member1} =
        Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})

      {:ok, member2} =
        Family.create_member(%{user_id: user.id, name: "Jake", relationship: "child"})

      {:ok, _a1} =
        Family.create_activity(%{
          member_id: member1.id,
          name: "Piano",
          day_of_week: day_name,
          start_time: ~T[15:00:00],
          end_time: ~T[16:00:00],
          location: "Music School"
        })

      {:ok, _a2} =
        Family.create_activity(%{
          member_id: member2.id,
          name: "Karate",
          day_of_week: day_name,
          start_time: ~T[15:30:00],
          end_time: ~T[16:30:00],
          location: "Dojo"
        })

      Nora.LLM.MockProvider
      |> expect(:chat, fn prompt, _opts ->
        assert prompt =~ "CONFLICT"
        assert prompt =~ "Piano"
        assert prompt =~ "Karate"
        {:ok, "Warning: Piano and Karate overlap at 3:30pm!"}
      end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts ->
        {:ok, %{sid: "conflict_sid"}}
      end)

      assert :ok = perform_job(Briefing, %{"user_id" => user.id})
    end

    test "SMS is under 1600 characters", %{user: user} do
      # LLM returns a long response
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok, String.duplicate("x", 2000)}
      end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, body, _opts ->
        assert String.length(body) <= 1600
        {:ok, %{sid: "truncated_sid"}}
      end)

      assert :ok = perform_job(Briefing, %{"user_id" => user.id})
    end

    test "gracefully handles LLM failure", %{user: user} do
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:error, :api_unavailable}
      end)

      # Should still return :ok (not crash), just log the error
      assert :ok = perform_job(Briefing, %{"user_id" => user.id})
    end

    test "gracefully handles SMS failure", %{user: user} do
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok, "Your morning briefing"}
      end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts ->
        {:error, :delivery_failed}
      end)

      # Should still return :ok (not crash), just log the error
      assert :ok = perform_job(Briefing, %{"user_id" => user.id})
    end

    test "handles user with no data gracefully", %{user: user} do
      # No events, tasks, emails, meals, or family — empty briefing
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok, "Good morning! You have a clear day ahead."}
      end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, body, _opts ->
        assert body =~ "clear day"
        {:ok, %{sid: "empty_sid"}}
      end)

      assert :ok = perform_job(Briefing, %{"user_id" => user.id})
    end
  end

  # Helper to convert day-of-week integer to name string
  defp day_of_week_name(1), do: "monday"
  defp day_of_week_name(2), do: "tuesday"
  defp day_of_week_name(3), do: "wednesday"
  defp day_of_week_name(4), do: "thursday"
  defp day_of_week_name(5), do: "friday"
  defp day_of_week_name(6), do: "saturday"
  defp day_of_week_name(7), do: "sunday"
end
