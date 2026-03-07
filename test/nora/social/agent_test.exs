defmodule Nora.Social.AgentTest do
  use Nora.DataCase

  alias Nora.LifeAdmin
  alias Nora.Social
  alias Nora.Social.Agent, as: SocialAgent

  import Mox
  import Nora.AccountsFixtures

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  # ── Contact Management ──────────────────────────────────────

  describe "add_contact/1" do
    test "adds a contact via the agent" do
      attrs = %{name: "Sarah", relationship: "friend", birthday: ~D[1990-06-15]}
      assert {:ok, contact} = SocialAgent.add_contact(attrs)
      assert contact.name == "Sarah"
      assert contact.relationship == "friend"
    end
  end

  describe "list_contacts/0" do
    test "lists all contacts" do
      {:ok, _} = SocialAgent.add_contact(%{name: "Alice"})
      {:ok, _} = SocialAgent.add_contact(%{name: "Bob"})
      assert {:ok, contacts} = SocialAgent.list_contacts()
      assert length(contacts) == 2
    end
  end

  describe "get_contact/1" do
    test "returns a contact by id" do
      {:ok, contact} = SocialAgent.add_contact(%{name: "Sarah"})
      assert {:ok, found} = SocialAgent.get_contact(contact.id)
      assert found.id == contact.id
    end

    test "returns error for nonexistent contact" do
      assert {:error, :not_found} = SocialAgent.get_contact(999_999)
    end
  end

  describe "update_contact/2" do
    test "updates a contact via the agent" do
      {:ok, contact} = SocialAgent.add_contact(%{name: "Sarah"})
      assert {:ok, updated} = SocialAgent.update_contact(contact.id, %{relationship: "BFF"})
      assert updated.relationship == "BFF"
    end

    test "returns error for nonexistent contact" do
      assert {:error, :not_found} = SocialAgent.update_contact(999_999, %{name: "X"})
    end
  end

  describe "delete_contact/1" do
    test "deletes a contact via the agent" do
      {:ok, contact} = SocialAgent.add_contact(%{name: "Sarah"})
      assert {:ok, _} = SocialAgent.delete_contact(contact.id)
      assert {:error, :not_found} = SocialAgent.get_contact(contact.id)
    end

    test "returns error for nonexistent contact" do
      assert {:error, :not_found} = SocialAgent.delete_contact(999_999)
    end
  end

  # ── Gift Management ─────────────────────────────────────────

  describe "add_gift/1" do
    test "adds a gift for a contact" do
      {:ok, contact} = SocialAgent.add_contact(%{name: "Sarah"})

      attrs = %{
        contact_id: contact.id,
        description: "Cookbook",
        occasion: "birthday",
        date: ~D[2025-06-15],
        well_received: true
      }

      assert {:ok, gift} = SocialAgent.add_gift(attrs)
      assert gift.description == "Cookbook"
    end
  end

  describe "gift_history/1" do
    test "returns gift history for a contact" do
      {:ok, contact} = SocialAgent.add_contact(%{name: "Sarah"})

      {:ok, _} =
        SocialAgent.add_gift(%{
          contact_id: contact.id,
          description: "Cookbook",
          date: ~D[2025-06-15]
        })

      assert {:ok, gifts} = SocialAgent.gift_history(contact.id)
      assert length(gifts) == 1
      assert hd(gifts).description == "Cookbook"
    end
  end

  describe "gift_memory/1" do
    test "returns memory of well-received gifts" do
      {:ok, contact} = SocialAgent.add_contact(%{name: "Sarah"})

      {:ok, _} =
        SocialAgent.add_gift(%{
          contact_id: contact.id,
          description: "the cookbook",
          occasion: "birthday",
          date: ~D[2025-06-15],
          well_received: true
        })

      assert {:ok, memory} = SocialAgent.gift_memory(contact.id)
      assert memory =~ "Sarah"
      assert memory =~ "the cookbook"
      assert memory =~ "well received"
    end

    test "returns message when no gifts exist" do
      {:ok, contact} = SocialAgent.add_contact(%{name: "Tom"})
      assert {:ok, memory} = SocialAgent.gift_memory(contact.id)
      assert memory =~ "No gift history"
    end

    test "returns not found message for nonexistent contact" do
      assert {:ok, memory} = SocialAgent.gift_memory(999_999)
      assert memory =~ "No contact found"
    end
  end

  # ── RSVP Management ─────────────────────────────────────────

  describe "add_rsvp/1" do
    test "adds an RSVP via the agent", %{user: user} do
      attrs = %{
        user_id: user.id,
        event_name: "Birthday Party",
        host: "Alice",
        date: ~D[2026-04-15],
        deadline: ~D[2026-04-01]
      }

      assert {:ok, rsvp} = SocialAgent.add_rsvp(attrs)
      assert rsvp.event_name == "Birthday Party"
    end
  end

  describe "list_rsvps/0" do
    test "lists all RSVPs", %{user: user} do
      {:ok, _} = SocialAgent.add_rsvp(%{user_id: user.id, event_name: "Party"})
      assert {:ok, rsvps} = SocialAgent.list_rsvps()
      assert length(rsvps) == 1
    end
  end

  describe "update_rsvp/2" do
    test "updates an RSVP status", %{user: user} do
      {:ok, rsvp} = SocialAgent.add_rsvp(%{user_id: user.id, event_name: "Party"})
      assert {:ok, updated} = SocialAgent.update_rsvp(rsvp.id, %{status: "accepted"})
      assert updated.status == "accepted"
    end

    test "returns error for nonexistent RSVP" do
      assert {:error, :not_found} = SocialAgent.update_rsvp(999_999, %{status: "accepted"})
    end
  end

  # ── RSVP Detection from Email ───────────────────────────────

  describe "detect_rsvp_from_email/2" do
    test "detects an RSVP from email using LLM", %{user: user} do
      message = %{
        id: 1,
        from: "alice@example.com",
        subject: "You're Invited!",
        snippet: "Please join us for a dinner party on April 15th. RSVP by April 1st.",
        tier: :"1"
      }

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok,
         """
         IS_INVITATION: true
         EVENT_NAME: Dinner Party
         HOST: Alice
         EVENT_DATE: 2026-04-15
         RSVP_DEADLINE: 2026-04-01
         """}
      end)

      assert {:ok, result} = SocialAgent.detect_rsvp_from_email(user, message)
      assert result.is_invitation == true
      assert result.event_name == "Dinner Party"
      assert result.host == "Alice"
      assert result.event_date == ~D[2026-04-15]
      assert result.rsvp_deadline == ~D[2026-04-01]
    end

    test "returns not an invitation when email is not an invite", %{user: user} do
      message = %{
        id: 2,
        from: "newsletter@example.com",
        subject: "Weekly Update",
        snippet: "Here's what's new this week",
        tier: :"2"
      }

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok,
         """
         IS_INVITATION: false
         EVENT_NAME: none
         HOST: none
         EVENT_DATE: none
         RSVP_DEADLINE: none
         """}
      end)

      assert {:ok, result} = SocialAgent.detect_rsvp_from_email(user, message)
      assert result.is_invitation == false
    end
  end

  # ── Birthday Reminders ──────────────────────────────────────

  describe "create_birthday_reminders/0" do
    test "creates LifeAdmin items for contacts with birthdays needing reminder" do
      today = Date.utc_today()
      birthday = Date.add(today, 7)

      {:ok, _} =
        Social.create_contact(%{
          name: "Sarah",
          birthday: Date.new!(1990, birthday.month, birthday.day),
          reminder_advance_days: 7
        })

      assert {:ok, count} = SocialAgent.create_birthday_reminders()
      assert count == 1

      items = LifeAdmin.list_active_items()
      assert length(items) == 1
      assert hd(items).source_agent == "social"
      assert hd(items).description =~ "Sarah"
      assert hd(items).description =~ "birthday"
    end

    test "includes gift suggestion when well-received gifts exist" do
      today = Date.utc_today()
      birthday = Date.add(today, 7)

      {:ok, contact} =
        Social.create_contact(%{
          name: "Sarah",
          birthday: Date.new!(1990, birthday.month, birthday.day),
          reminder_advance_days: 7
        })

      {:ok, _} =
        Social.create_gift(%{
          contact_id: contact.id,
          description: "the cookbook",
          well_received: true,
          date: ~D[2025-06-15]
        })

      assert {:ok, 1} = SocialAgent.create_birthday_reminders()

      items = LifeAdmin.list_active_items()
      assert hd(items).description =~ "the cookbook"
    end
  end

  # ── RSVP Deadline Reminders ─────────────────────────────────

  describe "create_rsvp_deadline_reminders/1" do
    test "creates LifeAdmin items for RSVPs due soon", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        Social.create_rsvp(%{
          user_id: user.id,
          event_name: "Dinner Party",
          deadline: Date.add(today, 3)
        })

      assert {:ok, count} = SocialAgent.create_rsvp_deadline_reminders(7)
      assert count == 1

      items = LifeAdmin.list_active_items()
      assert length(items) == 1
      assert hd(items).source_agent == "social"
      assert hd(items).description =~ "Dinner Party"
    end
  end

  # ── Overdue RSVP Escalation ─────────────────────────────────

  describe "escalate_overdue_rsvps/0" do
    test "creates escalation items for overdue RSVPs", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        Social.create_rsvp(%{
          user_id: user.id,
          event_name: "Overdue Event",
          deadline: Date.add(today, -3),
          status: "pending"
        })

      assert {:ok, count} = SocialAgent.escalate_overdue_rsvps()
      assert count == 1

      items = LifeAdmin.list_active_items()
      assert length(items) == 1
      assert hd(items).description =~ "OVERDUE RSVP"
      assert hd(items).description =~ "Overdue Event"
    end
  end

  # ── Event Planning ──────────────────────────────────────────

  describe "event_planning_suggestions/1" do
    test "returns dietary preferences for guests" do
      {:ok, c1} =
        Social.create_contact(%{name: "Veggie", dietary_preferences: "vegetarian"})

      {:ok, c2} = Social.create_contact(%{name: "No Pref"})

      {:ok, c3} =
        Social.create_contact(%{name: "GF", dietary_preferences: "gluten-free"})

      assert {:ok, suggestions} =
               SocialAgent.event_planning_suggestions([c1.id, c2.id, c3.id])

      assert length(suggestions) == 2
      names = Enum.map(suggestions, & &1.name)
      assert "Veggie" in names
      assert "GF" in names
    end
  end

  # ── PubSub Email Subscription ───────────────────────────────

  describe "email:triaged PubSub" do
    test "handles triaged email events for RSVP detection", %{user: user} do
      # Both Social and Finance agents subscribe to email:triaged and call LLM.chat
      Nora.LLM.MockProvider
      |> expect(:chat, 2, fn _prompt, _opts ->
        {:ok,
         """
         IS_INVITATION: true
         EVENT_NAME: Housewarming
         HOST: Bob
         EVENT_DATE: 2026-05-01
         RSVP_DEADLINE: 2026-04-15
         IS_BILL: false
         PAYEE: none
         AMOUNT: none
         DUE_DATE: none
         IS_SUBSCRIPTION: false
         SERVICE_NAME: none
         """}
      end)

      message = %{
        id: 10,
        from: "bob@example.com",
        subject: "Housewarming Party!",
        snippet: "Come celebrate our new home! RSVP by April 15",
        tier: :"1"
      }

      Phoenix.PubSub.broadcast(Nora.PubSub, "email:triaged", {:email_triaged, user, message})

      # Synchronize with agents that subscribe to email:triaged
      _ = :sys.get_state(SocialAgent)
      _ = :sys.get_state(Nora.Finance.Agent)
      _ = :sys.get_state(Nora.Family.Agent)

      rsvps = Social.list_rsvps()
      assert length(rsvps) == 1
      assert hd(rsvps).event_name == "Housewarming"
    end

    test "ignores tier 3 emails", %{user: user} do
      # No LLM expectation — should not be called

      message = %{
        id: 11,
        from: "spam@example.com",
        subject: "Spam Event",
        snippet: "You're invited to spam",
        tier: :"3"
      }

      Phoenix.PubSub.broadcast(Nora.PubSub, "email:triaged", {:email_triaged, user, message})
      _ = :sys.get_state(SocialAgent)
      _ = :sys.get_state(Nora.Finance.Agent)
      _ = :sys.get_state(Nora.Family.Agent)

      assert Social.list_rsvps() == []
    end
  end

  # ── Shared Data Visibility ──────────────────────────────────

  describe "shared data visibility" do
    test "contacts are shared — visible to all users" do
      {:ok, _} = SocialAgent.add_contact(%{name: "Shared Contact"})
      assert {:ok, contacts} = SocialAgent.list_contacts()
      assert length(contacts) == 1
    end

    test "RSVPs from one user are visible to all", %{user: user} do
      other_user = user_fixture()

      {:ok, _} =
        SocialAgent.add_rsvp(%{user_id: user.id, event_name: "Event A"})

      {:ok, _} =
        SocialAgent.add_rsvp(%{user_id: other_user.id, event_name: "Event B"})

      # list_rsvps returns ALL RSVPs (shared data)
      assert {:ok, rsvps} = SocialAgent.list_rsvps()
      assert length(rsvps) == 2
    end
  end
end
