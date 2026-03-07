defmodule Nora.SocialTest do
  use Nora.DataCase

  alias Nora.Social
  alias Nora.Social.Contact
  alias Nora.Social.Gift
  alias Nora.Social.Rsvp

  import Nora.AccountsFixtures

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  # ── Contacts CRUD ─────────────────────────────────────────

  describe "create_contact/1" do
    test "creates a contact with valid attrs" do
      attrs = %{
        name: "Sarah",
        relationship: "friend",
        birthday: ~D[1990-06-15],
        dietary_preferences: "vegetarian"
      }

      assert {:ok, %Contact{} = contact} = Social.create_contact(attrs)
      assert contact.name == "Sarah"
      assert contact.relationship == "friend"
      assert contact.birthday == ~D[1990-06-15]
      assert contact.dietary_preferences == "vegetarian"
      assert contact.reminder_advance_days == 7
      assert contact.privacy_tier == :shared
    end

    test "fails without name" do
      assert {:error, %Ecto.Changeset{}} = Social.create_contact(%{})
    end

    test "allows custom reminder advance days" do
      attrs = %{name: "Tom", reminder_advance_days: 14}
      assert {:ok, contact} = Social.create_contact(attrs)
      assert contact.reminder_advance_days == 14
    end

    test "rejects negative reminder advance days" do
      attrs = %{name: "Tom", reminder_advance_days: -1}
      assert {:error, changeset} = Social.create_contact(attrs)
      assert errors_on(changeset)[:reminder_advance_days]
    end
  end

  describe "get_contact/1" do
    test "returns a contact by id" do
      {:ok, contact} = Social.create_contact(%{name: "Sarah"})
      assert Social.get_contact(contact.id) == contact
    end

    test "returns nil for nonexistent id" do
      assert Social.get_contact(999_999) == nil
    end
  end

  describe "update_contact/2" do
    test "updates a contact" do
      {:ok, contact} = Social.create_contact(%{name: "Sarah"})
      assert {:ok, updated} = Social.update_contact(contact, %{relationship: "best friend"})
      assert updated.relationship == "best friend"
    end
  end

  describe "delete_contact/1" do
    test "deletes a contact" do
      {:ok, contact} = Social.create_contact(%{name: "Sarah"})
      assert {:ok, _} = Social.delete_contact(contact)
      assert Social.get_contact(contact.id) == nil
    end
  end

  # ── Contacts Queries ──────────────────────────────────────

  describe "list_contacts/0" do
    test "lists all contacts ordered by name" do
      {:ok, _} = Social.create_contact(%{name: "Zach"})
      {:ok, _} = Social.create_contact(%{name: "Alice"})

      contacts = Social.list_contacts()
      assert length(contacts) == 2
      assert hd(contacts).name == "Alice"
    end
  end

  describe "upcoming_birthdays/1" do
    test "returns contacts with birthdays within range" do
      today = Date.utc_today()

      upcoming =
        %{month: today.month, day: today.day} |> then(&Date.new!(today.year, &1.month, &1.day))

      birthday_soon = Date.add(upcoming, 5)
      birthday_far = Date.add(upcoming, 45)

      {:ok, _} =
        Social.create_contact(%{
          name: "Soon",
          birthday: Date.new!(1990, birthday_soon.month, birthday_soon.day)
        })

      {:ok, _} =
        Social.create_contact(%{
          name: "Far",
          birthday: Date.new!(1985, birthday_far.month, birthday_far.day)
        })

      upcoming = Social.upcoming_birthdays(30)
      assert length(upcoming) == 1
      assert hd(upcoming).name == "Soon"
    end
  end

  describe "birthdays_needing_reminder_today/0" do
    test "returns contacts whose reminder should fire today" do
      today = Date.utc_today()
      # Birthday in 7 days (default reminder_advance_days)
      birthday = Date.add(today, 7)

      {:ok, _} =
        Social.create_contact(%{
          name: "Reminder Due",
          birthday: Date.new!(1990, birthday.month, birthday.day),
          reminder_advance_days: 7
        })

      # Birthday in 3 days but reminder is 7 days — should NOT fire
      birthday_3 = Date.add(today, 3)

      {:ok, _} =
        Social.create_contact(%{
          name: "Not Yet",
          birthday: Date.new!(1990, birthday_3.month, birthday_3.day),
          reminder_advance_days: 7
        })

      contacts = Social.birthdays_needing_reminder_today()
      assert length(contacts) == 1
      assert hd(contacts).name == "Reminder Due"
    end
  end

  describe "days_until_next_occurrence/2" do
    test "calculates days until upcoming birthday this year" do
      today = ~D[2026-03-07]
      birthday = ~D[1990-06-15]
      assert Social.days_until_next_occurrence(birthday, today) == 100
    end

    test "wraps to next year for past birthday" do
      today = ~D[2026-03-07]
      birthday = ~D[1990-01-15]
      # Jan 15 2027 - Mar 7 2026 = 314 days
      assert Social.days_until_next_occurrence(birthday, today) == 314
    end

    test "returns 0 for today's birthday" do
      today = ~D[2026-03-07]
      birthday = ~D[1990-03-07]
      assert Social.days_until_next_occurrence(birthday, today) == 0
    end
  end

  # ── Gifts CRUD ────────────────────────────────────────────

  describe "create_gift/1" do
    test "creates a gift with valid attrs" do
      {:ok, contact} = Social.create_contact(%{name: "Sarah"})

      attrs = %{
        contact_id: contact.id,
        description: "Cookbook",
        occasion: "birthday",
        date: ~D[2025-06-15],
        well_received: true
      }

      assert {:ok, %Gift{} = gift} = Social.create_gift(attrs)
      assert gift.description == "Cookbook"
      assert gift.occasion == "birthday"
      assert gift.well_received == true
      assert gift.privacy_tier == :private
    end

    test "fails without required fields" do
      assert {:error, %Ecto.Changeset{}} = Social.create_gift(%{})
    end
  end

  describe "gifts_for_contact/1" do
    test "returns gifts for a contact ordered by date desc" do
      {:ok, contact} = Social.create_contact(%{name: "Sarah"})

      {:ok, _} =
        Social.create_gift(%{
          contact_id: contact.id,
          description: "Older Gift",
          date: ~D[2024-06-15]
        })

      {:ok, _} =
        Social.create_gift(%{
          contact_id: contact.id,
          description: "Newer Gift",
          date: ~D[2025-06-15]
        })

      gifts = Social.gifts_for_contact(contact.id)
      assert length(gifts) == 2
      assert hd(gifts).description == "Newer Gift"
    end
  end

  describe "well_received_gifts/1" do
    test "returns only well-received gifts" do
      {:ok, contact} = Social.create_contact(%{name: "Sarah"})

      {:ok, _} =
        Social.create_gift(%{
          contact_id: contact.id,
          description: "Loved It",
          well_received: true,
          date: ~D[2025-06-15]
        })

      {:ok, _} =
        Social.create_gift(%{
          contact_id: contact.id,
          description: "Meh",
          well_received: false,
          date: ~D[2025-06-15]
        })

      gifts = Social.well_received_gifts(contact.id)
      assert length(gifts) == 1
      assert hd(gifts).description == "Loved It"
    end
  end

  # ── RSVPs CRUD ────────────────────────────────────────────

  describe "create_rsvp/1" do
    test "creates an RSVP with valid attrs", %{user: user} do
      attrs = %{
        user_id: user.id,
        event_name: "Birthday Party",
        host: "Alice",
        date: ~D[2026-04-15],
        deadline: ~D[2026-04-01],
        status: "pending"
      }

      assert {:ok, %Rsvp{} = rsvp} = Social.create_rsvp(attrs)
      assert rsvp.event_name == "Birthday Party"
      assert rsvp.host == "Alice"
      assert rsvp.status == "pending"
      assert rsvp.privacy_tier == :shared
    end

    test "fails without event_name" do
      assert {:error, %Ecto.Changeset{}} = Social.create_rsvp(%{})
    end

    test "fails with invalid status", %{user: user} do
      attrs = %{user_id: user.id, event_name: "Party", status: "maybe"}
      assert {:error, changeset} = Social.create_rsvp(attrs)
      assert errors_on(changeset)[:status]
    end
  end

  describe "list_rsvps/0" do
    test "lists all RSVPs ordered by event date", %{user: user} do
      {:ok, _} =
        Social.create_rsvp(%{user_id: user.id, event_name: "Later", date: ~D[2026-05-01]})

      {:ok, _} =
        Social.create_rsvp(%{user_id: user.id, event_name: "Earlier", date: ~D[2026-04-01]})

      rsvps = Social.list_rsvps()
      assert length(rsvps) == 2
      assert hd(rsvps).event_name == "Earlier"
    end
  end

  describe "pending_rsvps/0" do
    test "returns only pending RSVPs", %{user: user} do
      {:ok, _} =
        Social.create_rsvp(%{
          user_id: user.id,
          event_name: "Pending Event",
          status: "pending",
          deadline: ~D[2026-04-01]
        })

      {:ok, _} =
        Social.create_rsvp(%{
          user_id: user.id,
          event_name: "Accepted Event",
          status: "accepted"
        })

      pending = Social.pending_rsvps()
      assert length(pending) == 1
      assert hd(pending).event_name == "Pending Event"
    end
  end

  describe "overdue_rsvps/0" do
    test "returns pending RSVPs past their deadline", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        Social.create_rsvp(%{
          user_id: user.id,
          event_name: "Overdue RSVP",
          deadline: Date.add(today, -3),
          status: "pending"
        })

      {:ok, _} =
        Social.create_rsvp(%{
          user_id: user.id,
          event_name: "Future RSVP",
          deadline: Date.add(today, 5),
          status: "pending"
        })

      overdue = Social.overdue_rsvps()
      assert length(overdue) == 1
      assert hd(overdue).event_name == "Overdue RSVP"
    end
  end

  describe "rsvps_due_soon/1" do
    test "returns pending RSVPs with deadlines within range", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        Social.create_rsvp(%{
          user_id: user.id,
          event_name: "Due Soon",
          deadline: Date.add(today, 3),
          status: "pending"
        })

      {:ok, _} =
        Social.create_rsvp(%{
          user_id: user.id,
          event_name: "Due Later",
          deadline: Date.add(today, 30),
          status: "pending"
        })

      soon = Social.rsvps_due_soon(7)
      assert length(soon) == 1
      assert hd(soon).event_name == "Due Soon"
    end
  end

  # ── Guest Dietary Preferences ─────────────────────────────

  describe "guest_dietary_preferences/1" do
    test "returns contacts with dietary preferences" do
      {:ok, c1} =
        Social.create_contact(%{name: "Veggie", dietary_preferences: "vegetarian"})

      {:ok, c2} = Social.create_contact(%{name: "No Pref"})

      {:ok, c3} =
        Social.create_contact(%{name: "Gluten Free", dietary_preferences: "gluten-free"})

      guests = Social.guest_dietary_preferences([c1.id, c2.id, c3.id])
      assert length(guests) == 2
      names = Enum.map(guests, & &1.name)
      assert "Veggie" in names
      assert "Gluten Free" in names
    end
  end
end
