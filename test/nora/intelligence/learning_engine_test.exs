defmodule Nora.Intelligence.LearningEngineTest do
  use Nora.DataCase

  alias Nora.Intelligence.LearningEngine
  alias Nora.Intelligence.LearningEvent
  alias Nora.Preferences

  setup do
    user = Nora.AccountsFixtures.user_fixture()
    pid = start_supervised!({LearningEngine, name: :"test_engine_#{System.unique_integer()}"})
    %{user: user, pid: pid}
  end

  describe "get_preferences/2" do
    test "returns preferences for a user and category", %{user: user} do
      {:ok, _} =
        Preferences.create_preference(%{
          user_id: user.id,
          category: "meal",
          key: "cuisine",
          value: "Italian",
          confidence: 0.8,
          source: "learned"
        })

      prefs = LearningEngine.get_preferences(user.id, "meal")
      assert length(prefs) == 1
      assert hd(prefs).key == "cuisine"
    end

    test "excludes soft-deleted preferences", %{user: user} do
      {:ok, pref} =
        Preferences.create_preference(%{
          user_id: user.id,
          category: "meal",
          key: "cuisine",
          value: "Thai",
          source: "learned"
        })

      {:ok, _} = Preferences.soft_delete_preference(pref)

      prefs = LearningEngine.get_preferences(user.id, "meal")
      assert prefs == []
    end
  end

  describe "record_signal/4" do
    test "creates a learning event", %{user: user} do
      :ok =
        LearningEngine.record_signal(user.id, "approval_approved", "calendar", %{
          action: "add_event"
        })

      events = Repo.all(LearningEvent)
      assert length(events) == 1
      event = hd(events)
      assert event.user_id == user.id
      assert event.event_type == "approval_approved"
      assert event.domain == "calendar"
    end
  end

  describe "boost_confidence/3" do
    test "increases confidence for an existing learned preference", %{user: user} do
      {:ok, pref} =
        Preferences.create_preference(%{
          user_id: user.id,
          category: "meal",
          key: "takeout_friday",
          value: "true",
          confidence: 0.5,
          source: "learned"
        })

      {:ok, updated} = LearningEngine.boost_confidence(pref.id, 0.1)
      assert_in_delta updated.confidence, 0.6, 0.01
    end

    test "caps confidence at 1.0", %{user: user} do
      {:ok, pref} =
        Preferences.create_preference(%{
          user_id: user.id,
          category: "meal",
          key: "takeout_friday",
          value: "true",
          confidence: 0.95,
          source: "learned"
        })

      {:ok, updated} = LearningEngine.boost_confidence(pref.id, 0.2)
      assert_in_delta updated.confidence, 1.0, 0.01
    end
  end

  describe "reduce_confidence/3" do
    test "decreases confidence for a preference", %{user: user} do
      {:ok, pref} =
        Preferences.create_preference(%{
          user_id: user.id,
          category: "meal",
          key: "takeout_friday",
          value: "true",
          confidence: 0.7,
          source: "learned"
        })

      {:ok, updated} = LearningEngine.reduce_confidence(pref.id, 0.2)
      assert_in_delta updated.confidence, 0.5, 0.01
    end

    test "soft-deletes preference when confidence drops below threshold", %{user: user} do
      {:ok, pref} =
        Preferences.create_preference(%{
          user_id: user.id,
          category: "meal",
          key: "takeout_friday",
          value: "true",
          confidence: 0.15,
          source: "learned"
        })

      {:ok, updated} = LearningEngine.reduce_confidence(pref.id, 0.1)
      assert not is_nil(updated.deleted_at)
    end
  end

  describe "learn_from_approval/2" do
    test "boosts confidence when approval matches existing preference", %{user: user} do
      {:ok, pref} =
        Preferences.create_preference(%{
          user_id: user.id,
          category: "calendar",
          key: "add_event",
          value: "approved",
          confidence: 0.5,
          source: "learned"
        })

      approval = %{
        user_id: user.id,
        agent: "calendar",
        action_type: "add_event",
        status: :approved
      }

      :ok = LearningEngine.learn_from_approval(approval)
      updated = Preferences.get_preference(pref.id)
      assert updated.confidence > 0.5
    end

    test "reduces confidence when approval is rejected", %{user: user} do
      {:ok, pref} =
        Preferences.create_preference(%{
          user_id: user.id,
          category: "calendar",
          key: "add_event",
          value: "approved",
          confidence: 0.8,
          source: "learned"
        })

      approval = %{
        user_id: user.id,
        agent: "calendar",
        action_type: "add_event",
        status: :rejected
      }

      :ok = LearningEngine.learn_from_approval(approval)
      updated = Preferences.get_preference(pref.id)
      assert updated.confidence < 0.8
    end

    test "creates new learned preference on first approval", %{user: user} do
      approval = %{
        user_id: user.id,
        agent: "meals",
        action_type: "order_takeout",
        status: :approved
      }

      :ok = LearningEngine.learn_from_approval(approval)
      prefs = Preferences.list_preferences(user.id, "meals")
      assert length(prefs) == 1
      pref = hd(prefs)
      assert pref.key == "order_takeout"
      assert pref.source == "learned"
      assert pref.confidence == 0.3
    end

    test "does not re-learn recently deleted preferences", %{user: user} do
      {:ok, pref} =
        Preferences.create_preference(%{
          user_id: user.id,
          category: "meals",
          key: "order_takeout",
          value: "approved",
          confidence: 0.5,
          source: "learned"
        })

      {:ok, _} = Preferences.soft_delete_preference(pref)

      approval = %{
        user_id: user.id,
        agent: "meals",
        action_type: "order_takeout",
        status: :approved
      }

      :ok = LearningEngine.learn_from_approval(approval)

      # Should not create a new preference
      prefs = Preferences.list_preferences(user.id, "meals")
      assert prefs == []
    end
  end
end
