defmodule NoraWeb.DashboardTabsTest do
  use NoraWeb.ConnCase

  import Nora.AccountsFixtures
  import Phoenix.LiveViewTest

  alias Nora.Approval.Approval, as: ApprovalSchema
  alias Nora.Calendar
  alias Nora.Family
  alias Nora.Repo
  alias Nora.Tasks

  # ── Helpers ──────────────────────────────────────────────────

  defp create_event(user, attrs \\ %{}) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    default = %{
      user_id: user.id,
      title: "Team Standup",
      start_time: now,
      end_time: DateTime.add(now, 3600, :second)
    }

    {:ok, event} = Calendar.create_event(Map.merge(default, attrs))
    event
  end

  defp create_task(user, attrs \\ %{}) do
    default = %{
      user_id: user.id,
      title: "Buy groceries",
      source: :todoist,
      external_id: "ext_#{System.unique_integer([:positive])}",
      priority: 1,
      due_date: Date.utc_today(),
      status: :pending
    }

    {:ok, task} = Tasks.create_task(Map.merge(default, attrs))
    task
  end

  defp create_approval(user, attrs \\ %{}) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    default = %{
      user_id: user.id,
      agent: "calendar",
      action_type: "create_event",
      payload: %{"title" => "Doctor Appointment"},
      status: :pending,
      expires_at: DateTime.add(now, 28_800, :second)
    }

    {:ok, approval} =
      %ApprovalSchema{}
      |> ApprovalSchema.changeset(Map.merge(default, attrs))
      |> Repo.insert()

    approval
  end

  defp create_family_member(user, attrs \\ %{}) do
    default = %{
      user_id: user.id,
      name: "Emma",
      relationship: "child"
    }

    {:ok, member} = Family.create_member(Map.merge(default, attrs))
    member
  end

  defp create_activity(member, attrs \\ %{}) do
    today = Date.utc_today() |> Date.day_of_week() |> day_name()

    default = %{
      member_id: member.id,
      name: "Soccer Practice",
      day_of_week: today,
      start_time: ~T[16:00:00],
      end_time: ~T[17:30:00]
    }

    {:ok, activity} = Family.create_activity(Map.merge(default, attrs))
    activity
  end

  defp day_name(1), do: "monday"
  defp day_name(2), do: "tuesday"
  defp day_name(3), do: "wednesday"
  defp day_name(4), do: "thursday"
  defp day_name(5), do: "friday"
  defp day_name(6), do: "saturday"
  defp day_name(7), do: "sunday"

  # ── Setup ────────────────────────────────────────────────────

  setup %{conn: conn} do
    user = user_fixture()
    conn = log_in_user(conn, user)
    %{conn: conn, user: user}
  end

  # ── Today Tab ────────────────────────────────────────────────

  describe "Today tab" do
    test "shows today's calendar events", %{conn: conn, user: user} do
      now = DateTime.utc_now() |> DateTime.truncate(:second)
      create_event(user, %{title: "Morning Meeting", start_time: now})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=today")
      assert has_element?(view, "#today-events")
      assert render(view) =~ "Morning Meeting"
    end

    test "shows today's tasks", %{conn: conn, user: user} do
      create_task(user, %{title: "Submit report", due_date: Date.utc_today()})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=today")
      assert has_element?(view, "#today-tasks")
      assert render(view) =~ "Submit report"
    end

    test "shows family schedule for today", %{conn: conn, user: user} do
      member = create_family_member(user, %{name: "Jake"})
      create_activity(member, %{name: "Piano Lesson"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=today")
      assert has_element?(view, "#today-family")
      assert render(view) =~ "Piano Lesson"
    end

    test "does not show other user's private events", %{conn: conn, user: _user} do
      other_user = user_fixture()
      now = DateTime.utc_now() |> DateTime.truncate(:second)
      create_event(other_user, %{title: "Private Doctor", privacy_tier: :private})

      create_event(other_user, %{
        title: "Shared Lunch",
        privacy_tier: :shared,
        start_time: now
      })

      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=today")
      refute html =~ "Private Doctor"
    end

    test "shows end-of-day recap section", %{conn: conn, user: user} do
      tomorrow = Date.utc_today() |> Date.add(1)

      tomorrow_start =
        DateTime.new!(tomorrow, ~T[10:00:00], "Etc/UTC")
        |> DateTime.truncate(:second)

      tomorrow_end =
        DateTime.new!(tomorrow, ~T[11:00:00], "Etc/UTC")
        |> DateTime.truncate(:second)

      create_event(user, %{
        title: "Tomorrow Meeting",
        start_time: tomorrow_start,
        end_time: tomorrow_end
      })

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=today")
      assert has_element?(view, "#end-of-day-recap")
      assert render(view) =~ "Tomorrow Meeting"
    end

    test "defaults to Today tab when no tab param given", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard")
      assert has_element?(view, "#today-view")
    end
  end

  # ── Approvals Tab ────────────────────────────────────────────

  describe "Approvals tab" do
    test "shows pending approvals for the user", %{conn: conn, user: user} do
      create_approval(user, %{
        agent: "calendar",
        action_type: "create_event",
        payload: %{"title" => "Team Lunch"}
      })

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=approvals")
      assert has_element?(view, "#approvals-view")
      assert render(view) =~ "Team Lunch"
    end

    test "does not show other user's approvals", %{conn: conn} do
      other_user = user_fixture()

      create_approval(other_user, %{
        payload: %{"title" => "Other User's Event"}
      })

      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=approvals")
      refute html =~ "Other User&#39;s Event"
    end

    test "approve button marks approval as approved", %{conn: conn, user: user} do
      approval = create_approval(user)

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=approvals")

      view
      |> element("#approve-btn-#{approval.id}")
      |> render_click()

      updated = Repo.get!(ApprovalSchema, approval.id)
      assert updated.status == :approved
    end

    test "reject button marks approval as rejected", %{conn: conn, user: user} do
      approval = create_approval(user)

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=approvals")

      view
      |> element("#reject-btn-#{approval.id}")
      |> render_click()

      updated = Repo.get!(ApprovalSchema, approval.id)
      assert updated.status == :rejected
    end

    test "delegate button marks approval as delegated", %{conn: conn, user: user} do
      _other_user = user_fixture()
      approval = create_approval(user)

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=approvals")

      view
      |> element("#delegate-btn-#{approval.id}")
      |> render_click()

      updated = Repo.get!(ApprovalSchema, approval.id)
      assert updated.status == :delegated
    end

    test "approved approval disappears from the queue", %{conn: conn, user: user} do
      approval = create_approval(user)

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=approvals")
      assert render(view) =~ "Doctor Appointment"

      view
      |> element("#approve-btn-#{approval.id}")
      |> render_click()

      refute render(view) =~ "Doctor Appointment"
    end

    test "shows empty state when no pending approvals", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=approvals")
      assert render(view) =~ "No pending approvals"
    end
  end

  # ── History Tab ──────────────────────────────────────────────

  describe "History tab" do
    test "shows all approvals including completed ones", %{conn: conn, user: user} do
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      create_approval(user, %{
        status: :approved,
        action_type: "create_event",
        responded_at: now
      })

      create_approval(user, %{
        status: :rejected,
        action_type: "complete_task",
        responded_at: now
      })

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=history")
      assert has_element?(view, "#history-view")
      assert render(view) =~ "create_event"
      assert render(view) =~ "complete_task"
    end

    test "filters by agent type", %{conn: conn, user: user} do
      create_approval(user, %{agent: "calendar", action_type: "create_event"})
      create_approval(user, %{agent: "tasks", action_type: "create_task"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=history")

      # Select calendar filter
      view
      |> form("#history-filter-form", %{filter: %{agent: "calendar"}})
      |> render_change()

      html = render(view)
      assert html =~ "create_event"
      refute html =~ "create_task"
    end

    test "filters by status", %{conn: conn, user: user} do
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      create_approval(user, %{
        status: :approved,
        action_type: "approved_action",
        responded_at: now
      })

      create_approval(user, %{
        status: :rejected,
        action_type: "rejected_action",
        responded_at: now
      })

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=history")

      view
      |> form("#history-filter-form", %{filter: %{status: "approved"}})
      |> render_change()

      html = render(view)
      assert html =~ "approved_action"
      refute html =~ "rejected_action"
    end

    test "does not show other user's history", %{conn: conn} do
      other_user = user_fixture()
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      create_approval(other_user, %{
        status: :approved,
        action_type: "secret_action",
        responded_at: now
      })

      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=history")
      refute html =~ "secret_action"
    end
  end

  # ── Tab Navigation ───────────────────────────────────────────

  describe "tab navigation" do
    test "clicking tab links switches views via patch", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard")
      assert has_element?(view, "#today-view")

      view
      |> element("#nav-approvals")
      |> render_click()

      assert has_element?(view, "#approvals-view")

      view
      |> element("#nav-history")
      |> render_click()

      assert has_element?(view, "#history-view")

      view
      |> element("#nav-today")
      |> render_click()

      assert has_element?(view, "#today-view")
    end
  end

  # ── PubSub Real-time ─────────────────────────────────────────

  describe "real-time PubSub updates" do
    test "new approval appears without page refresh", %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=approvals")
      refute render(view) =~ "New Calendar Event"

      # Simulate a new approval being broadcast
      approval = create_approval(user, %{payload: %{"title" => "New Calendar Event"}})

      Phoenix.PubSub.broadcast(
        Nora.PubSub,
        "approvals:#{user.id}",
        {:approval_created, approval}
      )

      # Allow time for the message to be processed
      assert render(view) =~ "New Calendar Event"
    end

    test "approval status change updates the view", %{conn: conn, user: user} do
      approval = create_approval(user)
      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=approvals")
      assert render(view) =~ "Doctor Appointment"

      # Simulate approval being approved externally (e.g. via SMS)
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      {:ok, updated} =
        approval
        |> ApprovalSchema.changeset(%{status: :approved, responded_at: now})
        |> Repo.update()

      Phoenix.PubSub.broadcast(
        Nora.PubSub,
        "approvals:#{user.id}",
        {:approval_updated, updated}
      )

      refute render(view) =~ "Doctor Appointment"
    end
  end

  # ── Privacy ──────────────────────────────────────────────────

  describe "privacy enforcement" do
    test "User A cannot see User B's private tasks on Today view", %{
      conn: conn,
      user: _user_a
    } do
      user_b = user_fixture()

      create_task(user_b, %{
        title: "Secret Task",
        privacy_tier: :private,
        due_date: Date.utc_today()
      })

      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=today")
      refute html =~ "Secret Task"
    end
  end

  # ── Mobile Responsive ───────────────────────────────────────

  describe "mobile responsive layout" do
    test "dashboard renders without errors", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard")
      # Verify all navigation items are rendered
      assert has_element?(view, "#nav-today")
      assert has_element?(view, "#nav-approvals")
      assert has_element?(view, "#nav-history")
    end
  end
end
