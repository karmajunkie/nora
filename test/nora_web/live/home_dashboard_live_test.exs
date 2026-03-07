defmodule NoraWeb.HomeDashboardLiveTest do
  use NoraWeb.ConnCase

  import Nora.AccountsFixtures
  import Phoenix.LiveViewTest

  alias Nora.Calendar
  alias Nora.Home
  alias Nora.Meals
  alias Nora.Tasks

  describe "unauthenticated access" do
    test "loads without authentication", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/dashboard/home")
      assert html =~ "Home Display"
    end
  end

  describe "schedule section" do
    test "shows today's calendar events per user", %{conn: conn} do
      user = user_fixture(%{email: "alice@example.com"})
      today = Date.utc_today()
      start_dt = DateTime.new!(today, ~T[09:00:00], "Etc/UTC")
      end_dt = DateTime.new!(today, ~T[10:00:00], "Etc/UTC")

      {:ok, _event} =
        Calendar.create_event(%{
          user_id: user.id,
          title: "Team Standup",
          start_time: start_dt,
          end_time: end_dt,
          privacy_tier: :shared
        })

      {:ok, view, _html} = live(conn, ~p"/dashboard/home")
      assert has_element?(view, "#schedule-section")
      assert render(view) =~ "Team Standup"
    end

    test "does not show private events", %{conn: conn} do
      user = user_fixture()
      today = Date.utc_today()
      start_dt = DateTime.new!(today, ~T[14:00:00], "Etc/UTC")
      end_dt = DateTime.new!(today, ~T[15:00:00], "Etc/UTC")

      {:ok, _event} =
        Calendar.create_event(%{
          user_id: user.id,
          title: "Private Doctor Visit",
          start_time: start_dt,
          end_time: end_dt,
          privacy_tier: :private
        })

      {:ok, _view, html} = live(conn, ~p"/dashboard/home")
      refute html =~ "Private Doctor Visit"
    end

    test "shows strategic events with redacted title", %{conn: conn} do
      user = user_fixture()
      today = Date.utc_today()
      start_dt = DateTime.new!(today, ~T[14:00:00], "Etc/UTC")
      end_dt = DateTime.new!(today, ~T[15:00:00], "Etc/UTC")

      {:ok, _event} =
        Calendar.create_event(%{
          user_id: user.id,
          title: "Therapy Session",
          start_time: start_dt,
          end_time: end_dt,
          privacy_tier: :strategic
        })

      {:ok, _view, html} = live(conn, ~p"/dashboard/home")
      refute html =~ "Therapy Session"
      assert html =~ "Appointment"
    end
  end

  describe "weather section" do
    test "shows weather widget", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard/home")
      assert has_element?(view, "#weather-section")
    end
  end

  describe "dinner section" do
    test "shows tonight's dinner from meal plan", %{conn: conn} do
      user = user_fixture()
      today = Date.utc_today()

      {:ok, _meal} =
        Meals.create_meal(%{
          user_id: user.id,
          recipe_name: "Grilled Salmon with Veggies",
          meal_type: "dinner",
          date: today
        })

      {:ok, view, _html} = live(conn, ~p"/dashboard/home")
      assert has_element?(view, "#dinner-section")
      assert render(view) =~ "Grilled Salmon with Veggies"
    end

    test "shows fallback when no dinner planned", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard/home")
      assert has_element?(view, "#dinner-section")
      assert render(view) =~ "No dinner planned"
    end
  end

  describe "tasks section" do
    test "shows active task assignments", %{conn: conn} do
      user = user_fixture()
      today = Date.utc_today()

      {:ok, _task} =
        Tasks.create_task(%{
          user_id: user.id,
          title: "Pick up Jake at 3:15",
          source: :todoist,
          due_date: today,
          priority: 1,
          privacy_tier: :shared
        })

      {:ok, view, _html} = live(conn, ~p"/dashboard/home")
      assert has_element?(view, "#tasks-section")
      assert render(view) =~ "Pick up Jake at 3:15"
    end

    test "does not show private tasks", %{conn: conn} do
      user = user_fixture()
      today = Date.utc_today()

      {:ok, _task} =
        Tasks.create_task(%{
          user_id: user.id,
          title: "Secret task",
          source: :todoist,
          due_date: today,
          priority: 1,
          privacy_tier: :private
        })

      {:ok, _view, html} = live(conn, ~p"/dashboard/home")
      refute html =~ "Secret task"
    end
  end

  describe "countdowns section" do
    test "shows upcoming event countdowns", %{conn: conn} do
      user = user_fixture()
      future = Date.add(Date.utc_today(), 3)
      start_dt = DateTime.new!(future, ~T[19:00:00], "Etc/UTC")
      end_dt = DateTime.new!(future, ~T[21:00:00], "Etc/UTC")

      {:ok, _event} =
        Calendar.create_event(%{
          user_id: user.id,
          title: "Emma's Recital",
          start_time: start_dt,
          end_time: end_dt,
          privacy_tier: :shared
        })

      {:ok, view, _html} = live(conn, ~p"/dashboard/home")
      assert has_element?(view, "#countdowns-section")
      assert render(view) =~ "Emma&#39;s Recital"
      assert render(view) =~ "3 days"
    end
  end

  describe "message board section" do
    test "shows posted messages", %{conn: conn} do
      user = user_fixture()

      {:ok, _msg} =
        Home.create_message(%{
          user_id: user.id,
          content: "Remember to water the plants!",
          posted_at: DateTime.utc_now()
        })

      {:ok, view, _html} = live(conn, ~p"/dashboard/home")
      assert has_element?(view, "#messages-section")
      assert render(view) =~ "Remember to water the plants!"
    end

    test "receives real-time message updates via PubSub", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard/home")

      user = user_fixture()

      {:ok, _msg} =
        Home.create_message(%{
          user_id: user.id,
          content: "New note just posted!",
          posted_at: DateTime.utc_now()
        })

      assert render(view) =~ "New note just posted!"
    end
  end

  describe "night mode" do
    test "night mode can be toggled", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard/home")
      assert has_element?(view, "#night-mode-toggle")
    end
  end

  describe "no private data" do
    test "private calendar events are excluded", %{conn: conn} do
      user = user_fixture()
      today = Date.utc_today()

      {:ok, _shared} =
        Calendar.create_event(%{
          user_id: user.id,
          title: "Shared Meeting",
          start_time: DateTime.new!(today, ~T[09:00:00], "Etc/UTC"),
          end_time: DateTime.new!(today, ~T[10:00:00], "Etc/UTC"),
          privacy_tier: :shared
        })

      {:ok, _private} =
        Calendar.create_event(%{
          user_id: user.id,
          title: "Private Appointment",
          start_time: DateTime.new!(today, ~T[11:00:00], "Etc/UTC"),
          end_time: DateTime.new!(today, ~T[12:00:00], "Etc/UTC"),
          privacy_tier: :private
        })

      {:ok, _view, html} = live(conn, ~p"/dashboard/home")
      assert html =~ "Shared Meeting"
      refute html =~ "Private Appointment"
    end

    test "private tasks are excluded", %{conn: conn} do
      user = user_fixture()
      today = Date.utc_today()

      {:ok, _shared} =
        Tasks.create_task(%{
          user_id: user.id,
          title: "Shared Task",
          source: :todoist,
          due_date: today,
          priority: 1,
          privacy_tier: :shared
        })

      {:ok, _private} =
        Tasks.create_task(%{
          user_id: user.id,
          title: "Private Task",
          source: :todoist,
          due_date: today,
          priority: 1,
          privacy_tier: :private
        })

      {:ok, _view, html} = live(conn, ~p"/dashboard/home")
      assert html =~ "Shared Task"
      refute html =~ "Private Task"
    end
  end
end
