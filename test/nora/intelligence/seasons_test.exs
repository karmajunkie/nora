defmodule Nora.Intelligence.SeasonsTest do
  use ExUnit.Case, async: true

  alias Nora.Intelligence.Seasons

  describe "season/1" do
    test "returns winter for January" do
      assert Seasons.season(~D[2026-01-15]) == :winter
    end

    test "returns spring for April" do
      assert Seasons.season(~D[2026-04-10]) == :spring
    end

    test "returns summer for July" do
      assert Seasons.season(~D[2026-07-20]) == :summer
    end

    test "returns fall for October" do
      assert Seasons.season(~D[2026-10-05]) == :fall
    end
  end

  describe "school_period/1" do
    test "returns summer_break for July" do
      assert Seasons.school_period(~D[2026-07-15]) == :summer_break
    end

    test "returns school_year for October" do
      assert Seasons.school_period(~D[2026-10-15]) == :school_year
    end

    test "returns winter_break for late December" do
      assert Seasons.school_period(~D[2026-12-25]) == :winter_break
    end

    test "returns spring_break for mid-March" do
      assert Seasons.school_period(~D[2026-03-15]) == :spring_break
    end
  end

  describe "upcoming_holidays/2" do
    test "returns holidays within the lookahead window" do
      # First day of December — Christmas is 25 days away
      holidays = Seasons.upcoming_holidays(~D[2026-12-01], 30)
      names = Enum.map(holidays, & &1.name)
      assert "Christmas" in names
    end

    test "returns empty list when no holidays are near" do
      # Mid-February — nothing in a 5 day window
      holidays = Seasons.upcoming_holidays(~D[2026-02-15], 5)
      assert holidays == []
    end
  end

  describe "contextual_triggers/1" do
    test "includes back_to_school in September" do
      triggers = Seasons.contextual_triggers(~D[2026-09-01])
      assert :back_to_school in triggers
    end

    test "includes holiday_planning in November" do
      triggers = Seasons.contextual_triggers(~D[2026-11-10])
      assert :holiday_planning in triggers
    end

    test "includes summer_activities in June" do
      triggers = Seasons.contextual_triggers(~D[2026-06-15])
      assert :summer_activities in triggers
    end

    test "includes tax_season in March" do
      triggers = Seasons.contextual_triggers(~D[2026-03-10])
      assert :tax_season in triggers
    end

    test "includes new_year_planning in January" do
      triggers = Seasons.contextual_triggers(~D[2026-01-05])
      assert :new_year_planning in triggers
    end
  end
end
