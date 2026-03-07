defmodule NoraWeb.DashboardExtraTabsTest do
  use NoraWeb.ConnCase

  import Nora.AccountsFixtures
  import Phoenix.LiveViewTest

  alias Nora.Finance
  alias Nora.Health
  alias Nora.Preferences
  alias Nora.Routines
  alias Nora.Social

  # ── Helpers ──────────────────────────────────────────────────

  defp create_bill(user, attrs \\ %{}) do
    default = %{
      detected_in_user_id: user.id,
      payee: "Electric Company",
      amount: Decimal.new("125.00"),
      due_date: Date.add(Date.utc_today(), 5),
      status: "pending"
    }

    {:ok, bill} = Finance.create_bill(Map.merge(default, attrs))
    bill
  end

  defp create_subscription(user, attrs \\ %{}) do
    default = %{
      detected_in_user_id: user.id,
      service_name: "Netflix",
      amount: Decimal.new("15.99"),
      frequency: "monthly",
      next_renewal_date: Date.add(Date.utc_today(), 10)
    }

    {:ok, sub} = Finance.create_subscription(Map.merge(default, attrs))
    sub
  end

  defp create_contact(attrs \\ %{}) do
    default = %{
      name: "Jane Smith",
      relationship: "friend",
      birthday: ~D[1990-06-15]
    }

    {:ok, contact} = Social.create_contact(Map.merge(default, attrs))
    contact
  end

  defp create_gift(user, contact, attrs \\ %{}) do
    default = %{
      contact_id: contact.id,
      user_id: user.id,
      occasion: "Birthday",
      date: ~D[2025-06-15],
      description: "Book on gardening"
    }

    {:ok, gift} = Social.create_gift(Map.merge(default, attrs))
    gift
  end

  defp create_rsvp(user, attrs \\ %{}) do
    default = %{
      user_id: user.id,
      event_name: "Wedding Reception",
      host: "John & Mary",
      date: Date.add(Date.utc_today(), 14),
      deadline: Date.add(Date.utc_today(), 7),
      status: "pending"
    }

    {:ok, rsvp} = Social.create_rsvp(Map.merge(default, attrs))
    rsvp
  end

  defp create_habit(user, attrs \\ %{}) do
    default = %{
      user_id: user.id,
      name: "Morning Meditation",
      goal_frequency: "daily"
    }

    {:ok, habit} = Routines.create_habit(Map.merge(default, attrs))
    habit
  end

  defp create_preference(user, attrs \\ %{}) do
    default = %{
      user_id: user.id,
      category: "meal",
      key: "preferred_cuisine",
      value: "Italian"
    }

    {:ok, pref} = Preferences.create_preference(Map.merge(default, attrs))
    pref
  end

  defp create_health_record(user, attrs \\ %{}) do
    default = %{
      user_id: user.id,
      record_type: "appointment",
      description: "Annual checkup",
      provider: "Dr. Smith",
      next_date: Date.add(Date.utc_today(), 30)
    }

    {:ok, record} = Health.create_record(Map.merge(default, attrs))
    record
  end

  # ── Finance Tab ────────────────────────────────────────────

  describe "finance tab" do
    setup %{conn: conn} do
      user = user_fixture()
      conn = log_in_user(conn, user)
      %{conn: conn, user: user}
    end

    test "shows bills and subscriptions", %{conn: conn, user: user} do
      create_bill(user, %{payee: "Water Utility"})
      create_subscription(user, %{service_name: "Spotify"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=finance")

      assert has_element?(view, "#finance-view")
      assert has_element?(view, "#bills-section")
      assert has_element?(view, "#subscriptions-section")
      assert render(view) =~ "Water Utility"
      assert render(view) =~ "Spotify"
    end

    test "shows empty state when no bills", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=finance")
      assert html =~ "No bills"
    end

    test "shows shared financial data to both users", %{conn: conn, user: user_a} do
      user_b = user_fixture()
      create_bill(user_a, %{payee: "Shared Electric"})

      # User B can also see the bill
      conn_b = Phoenix.ConnTest.build_conn() |> log_in_user(user_b)
      {:ok, _view, html} = live(conn_b, ~p"/dashboard?tab=finance")
      assert html =~ "Shared Electric"

      # User A sees it too
      {:ok, _view, html_a} = live(conn, ~p"/dashboard?tab=finance")
      assert html_a =~ "Shared Electric"
    end

    test "shows bill status badges", %{conn: conn, user: user} do
      create_bill(user, %{payee: "Overdue Gas", status: "overdue"})
      create_bill(user, %{payee: "Paid Water", status: "paid"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=finance")

      assert render(view) =~ "Overdue Gas"
      assert render(view) =~ "Paid Water"
      assert render(view) =~ "overdue"
      assert render(view) =~ "paid"
    end
  end

  # ── Social Tab ─────────────────────────────────────────────

  describe "social tab" do
    setup %{conn: conn} do
      user = user_fixture()
      conn = log_in_user(conn, user)
      %{conn: conn, user: user}
    end

    test "shows contacts with birthdays", %{conn: conn} do
      create_contact(%{name: "Alice Wonder", birthday: ~D[1985-03-15]})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=social")

      assert has_element?(view, "#social-view")
      assert has_element?(view, "#contacts-section")
      assert render(view) =~ "Alice Wonder"
    end

    test "shows gift history for contacts", %{conn: conn, user: user} do
      contact = create_contact(%{name: "Bob Builder"})
      create_gift(user, contact, %{description: "Lego set"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=social")

      assert render(view) =~ "Bob Builder"
      assert render(view) =~ "Lego set"
    end

    test "shows upcoming RSVPs", %{conn: conn, user: user} do
      create_rsvp(user, %{event_name: "Holiday Party"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=social")

      assert has_element?(view, "#rsvps-section")
      assert render(view) =~ "Holiday Party"
    end

    test "shows empty state when no contacts", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=social")
      assert html =~ "No contacts"
    end
  end

  # ── Habits Tab ─────────────────────────────────────────────

  describe "habits tab" do
    setup %{conn: conn} do
      user = user_fixture()
      conn = log_in_user(conn, user)
      %{conn: conn, user: user}
    end

    test "shows user's habits with streaks", %{conn: conn, user: user} do
      create_habit(user, %{name: "Evening Walk", current_streak: 5, best_streak: 10})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=habits")

      assert has_element?(view, "#habits-view")
      assert render(view) =~ "Evening Walk"
      assert render(view) =~ "5"
    end

    test "habits are private — User A cannot see User B's habits", %{conn: conn} do
      user_b = user_fixture()
      create_habit(user_b, %{name: "Secret Habit"})

      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=habits")
      refute html =~ "Secret Habit"
    end

    test "shows empty state when no habits", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=habits")
      assert html =~ "No habits"
    end
  end

  # ── Preferences Tab ───────────────────────────────────────

  describe "preferences tab" do
    setup %{conn: conn} do
      user = user_fixture()
      conn = log_in_user(conn, user)
      %{conn: conn, user: user}
    end

    test "shows user's preferences", %{conn: conn, user: user} do
      create_preference(user, %{category: "meal", key: "favorite_food", value: "Sushi"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=preferences")

      assert has_element?(view, "#preferences-view")
      assert render(view) =~ "favorite_food"
      assert render(view) =~ "Sushi"
    end

    test "preferences are private — User A cannot see User B's preferences", %{conn: conn} do
      user_b = user_fixture()
      create_preference(user_b, %{category: "secret", key: "hidden", value: "Private Data"})

      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=preferences")
      refute html =~ "Private Data"
    end

    test "can delete a preference", %{conn: conn, user: user} do
      pref = create_preference(user, %{key: "deletable", value: "Remove me"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=preferences")
      assert render(view) =~ "Remove me"

      view
      |> element("#delete-pref-#{pref.id}")
      |> render_click()

      refute render(view) =~ "Remove me"
    end

    test "can edit a preference", %{conn: conn, user: user} do
      pref = create_preference(user, %{key: "editable", value: "Old Value"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=preferences")

      view
      |> element("#edit-pref-#{pref.id}")
      |> render_click()

      assert has_element?(view, "#pref-edit-form-#{pref.id}")

      view
      |> form("#pref-edit-form-#{pref.id}", %{preference: %{value: "New Value"}})
      |> render_submit()

      assert render(view) =~ "New Value"
      refute render(view) =~ "Old Value"
    end

    test "shows empty state when no preferences", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=preferences")
      assert html =~ "No preferences"
    end
  end

  # ── Health Tab ─────────────────────────────────────────────

  describe "health tab" do
    setup %{conn: conn} do
      user = user_fixture()
      conn = log_in_user(conn, user)
      %{conn: conn, user: user}
    end

    test "shows user's health records", %{conn: conn, user: user} do
      create_health_record(user, %{description: "Dental cleaning", record_type: "appointment"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=health")

      assert has_element?(view, "#health-view")
      assert render(view) =~ "Dental cleaning"
    end

    test "health records are private — User A cannot see User B's records", %{conn: conn} do
      user_b = user_fixture()
      create_health_record(user_b, %{description: "Secret Appointment"})

      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=health")
      refute html =~ "Secret Appointment"
    end

    test "shows empty state when no records", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=health")
      assert html =~ "No health records"
    end
  end
end
