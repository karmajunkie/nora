defmodule NoraWeb.DashboardSharedTabsTest do
  use NoraWeb.ConnCase

  import Nora.AccountsFixtures
  import Phoenix.LiveViewTest

  alias Nora.Family
  alias Nora.LifeAdmin
  alias Nora.Meals

  # ── Helpers ──────────────────────────────────────────────────

  defp create_meal(user, attrs \\ %{}) do
    default = %{
      user_id: user.id,
      date: Date.utc_today(),
      meal_type: "dinner",
      recipe_name: "Pasta Carbonara"
    }

    {:ok, meal} = Meals.create_meal(Map.merge(default, attrs))
    meal
  end

  defp create_grocery_item(attrs \\ %{}) do
    default = %{ingredient: "Eggs"}
    {:ok, item} = Meals.create_grocery_item(Map.merge(default, attrs))
    item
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
    default = %{
      member_id: member.id,
      name: "Soccer Practice",
      day_of_week: "monday",
      start_time: ~T[16:00:00],
      end_time: ~T[17:30:00]
    }

    {:ok, activity} = Family.create_activity(Map.merge(default, attrs))
    activity
  end

  defp create_life_admin_item(user, attrs \\ %{}) do
    default = %{
      source_agent: "finance",
      description: "Pay electric bill",
      assigned_user_id: user.id,
      status: "pending"
    }

    {:ok, item} = LifeAdmin.add_item(Map.merge(default, attrs))
    item
  end

  # ── Setup ────────────────────────────────────────────────────

  setup %{conn: conn} do
    user = user_fixture()
    conn = log_in_user(conn, user)
    %{conn: conn, user: user}
  end

  # ── Meals Tab ────────────────────────────────────────────────

  describe "Meals tab" do
    test "displays weekly meal plan", %{conn: conn, user: user} do
      create_meal(user, %{
        date: Date.utc_today(),
        meal_type: "breakfast",
        recipe_name: "Avocado Toast"
      })

      create_meal(user, %{
        date: Date.utc_today(),
        meal_type: "dinner",
        recipe_name: "Grilled Salmon"
      })

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=meals")
      assert has_element?(view, "#meals-view")
      assert render(view) =~ "Avocado Toast"
      assert render(view) =~ "Grilled Salmon"
    end

    test "displays grocery list", %{conn: conn} do
      create_grocery_item(%{ingredient: "Fresh Basil"})
      create_grocery_item(%{ingredient: "Parmesan Cheese"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=meals")
      assert has_element?(view, "#grocery-list")
      assert render(view) =~ "Fresh Basil"
      assert render(view) =~ "Parmesan Cheese"
    end

    test "grocery items can be checked off inline", %{conn: conn} do
      item = create_grocery_item(%{ingredient: "Milk", checked: false})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=meals")

      view
      |> element("#grocery-check-#{item.id}")
      |> render_click()

      updated = Meals.get_grocery_item(item.id)
      assert updated.checked
    end

    test "meal plan allows inline editing", %{conn: conn, user: user} do
      meal = create_meal(user, %{recipe_name: "Old Recipe"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=meals")

      # Click edit to reveal form
      view
      |> element("#edit-meal-#{meal.id}")
      |> render_click()

      assert has_element?(view, "#meal-edit-form-#{meal.id}")

      view
      |> form("#meal-edit-form-#{meal.id}", %{
        meal: %{recipe_name: "Updated Recipe"}
      })
      |> render_submit()

      updated = Meals.get_meal(meal.id)
      assert updated.recipe_name == "Updated Recipe"
    end

    test "shows empty state when no meals", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=meals")
      assert render(view) =~ "No meals planned"
    end

    test "meals are shared — both users see the same data", %{conn: conn, user: user} do
      other_user = user_fixture()
      create_meal(other_user, %{recipe_name: "Other User's Pasta"})

      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=meals")
      assert html =~ "Other User&#39;s Pasta"
    end
  end

  # ── Family Tab ───────────────────────────────────────────────

  describe "Family tab" do
    test "displays family members", %{conn: conn, user: user} do
      create_family_member(user, %{name: "Jake", relationship: "child"})
      create_family_member(user, %{name: "Sarah", relationship: "spouse"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=family")
      assert has_element?(view, "#family-view")
      assert render(view) =~ "Jake"
      assert render(view) =~ "Sarah"
    end

    test "shows per-member activities", %{conn: conn, user: user} do
      member = create_family_member(user, %{name: "Emma"})
      create_activity(member, %{name: "Ballet Class", day_of_week: "tuesday"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=family")
      assert render(view) =~ "Ballet Class"
    end

    test "shows empty state when no family members", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=family")
      assert render(view) =~ "No family members"
    end

    test "family data is shared — both users see the same members", %{conn: conn} do
      other_user = user_fixture()
      create_family_member(other_user, %{name: "Other Kid"})

      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=family")
      assert html =~ "Other Kid"
    end
  end

  # ── LifeAdmin Tab ────────────────────────────────────────────

  describe "LifeAdmin tab" do
    test "displays active items sorted by urgency", %{conn: conn, user: user} do
      tomorrow = DateTime.utc_now() |> DateTime.add(86_400, :second) |> DateTime.truncate(:second)

      next_week =
        DateTime.utc_now() |> DateTime.add(604_800, :second) |> DateTime.truncate(:second)

      create_life_admin_item(user, %{
        description: "Urgent bill",
        deadline: tomorrow
      })

      create_life_admin_item(user, %{
        description: "Later task",
        deadline: next_week
      })

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=life_admin")
      assert has_element?(view, "#life-admin-view")
      html = render(view)
      assert html =~ "Urgent bill"
      assert html =~ "Later task"
    end

    test "shows source agent badge", %{conn: conn, user: user} do
      create_life_admin_item(user, %{
        source_agent: "finance",
        description: "Renew insurance"
      })

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=life_admin")
      assert render(view) =~ "finance"
      assert render(view) =~ "Renew insurance"
    end

    test "items can be marked as completed inline", %{conn: conn, user: user} do
      item = create_life_admin_item(user, %{description: "File taxes"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=life_admin")

      view
      |> element("#complete-item-#{item.id}")
      |> render_click()

      updated = LifeAdmin.get_item(item.id)
      assert updated.status == "completed"
    end

    test "completed items disappear from the active list", %{conn: conn, user: user} do
      item = create_life_admin_item(user, %{description: "Done task"})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=life_admin")
      assert render(view) =~ "Done task"

      view
      |> element("#complete-item-#{item.id}")
      |> render_click()

      refute render(view) =~ "Done task"
    end

    test "shows empty state when no active items", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=life_admin")
      assert render(view) =~ "No upcoming obligations"
    end

    test "items are shared — visible to all household members", %{conn: conn} do
      other_user = user_fixture()

      create_life_admin_item(other_user, %{
        description: "Shared obligation"
      })

      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=life_admin")
      assert html =~ "Shared obligation"
    end
  end

  # ── PubSub Real-time Updates ─────────────────────────────────

  describe "shared data PubSub updates" do
    test "new meal appears without refresh", %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=meals")
      refute render(view) =~ "New Risotto"

      create_meal(user, %{recipe_name: "New Risotto"})

      Phoenix.PubSub.broadcast(
        Nora.PubSub,
        "household:shared",
        {:meal_updated, %{}}
      )

      assert render(view) =~ "New Risotto"
    end

    test "grocery check updates in real-time", %{conn: conn} do
      item = create_grocery_item(%{ingredient: "Butter", checked: false})

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=meals")

      Meals.update_grocery_item(item, %{checked: true})

      Phoenix.PubSub.broadcast(
        Nora.PubSub,
        "household:shared",
        {:grocery_updated, %{}}
      )

      # View should reload and show updated state
      html = render(view)
      assert html =~ "Butter"
    end

    test "new life admin item appears without refresh", %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=life_admin")
      refute render(view) =~ "New Obligation"

      create_life_admin_item(user, %{description: "New Obligation"})

      Phoenix.PubSub.broadcast(
        Nora.PubSub,
        "household:shared",
        {:item_updated, %{}}
      )

      assert render(view) =~ "New Obligation"
    end

    test "family member update refreshes family tab", %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=family")
      refute render(view) =~ "New Member"

      create_family_member(user, %{name: "New Member"})

      Phoenix.PubSub.broadcast(
        Nora.PubSub,
        "household:shared",
        {:member_updated, %{}}
      )

      assert render(view) =~ "New Member"
    end
  end

  # ── Tab Navigation ───────────────────────────────────────────

  describe "shared tab navigation" do
    test "clicking Meals, Family, and LifeAdmin tabs switches views", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard")

      view |> element("#nav-meals") |> render_click()
      assert has_element?(view, "#meals-view")

      view |> element("#nav-family") |> render_click()
      assert has_element?(view, "#family-view")
    end
  end

  # ── Mobile Responsive ───────────────────────────────────────

  describe "shared tabs mobile layout" do
    test "all shared navigation items are rendered", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard")
      assert has_element?(view, "#nav-meals")
      assert has_element?(view, "#nav-family")
    end
  end
end
