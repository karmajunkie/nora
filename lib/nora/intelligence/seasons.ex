defmodule Nora.Intelligence.Seasons do
  @moduledoc """
  Seasonal and temporal awareness for contextual intelligence.

  Provides knowledge of seasons, school calendars, holidays, and
  annual patterns to trigger contextual awareness in agents.
  """

  @type holiday :: %{name: String.t(), month: integer(), day: integer()}

  @holidays [
    %{name: "New Year's Day", month: 1, day: 1},
    %{name: "Valentine's Day", month: 2, day: 14},
    %{name: "St. Patrick's Day", month: 3, day: 17},
    %{name: "Easter", month: 4, day: 12},
    %{name: "Mother's Day", month: 5, day: 10},
    %{name: "Father's Day", month: 6, day: 21},
    %{name: "Independence Day", month: 7, day: 4},
    %{name: "Labor Day", month: 9, day: 1},
    %{name: "Halloween", month: 10, day: 31},
    %{name: "Thanksgiving", month: 11, day: 27},
    %{name: "Christmas", month: 12, day: 25},
    %{name: "New Year's Eve", month: 12, day: 31}
  ]

  @doc """
  Returns the season for a given date.
  """
  @spec season(Date.t()) :: :winter | :spring | :summer | :fall
  def season(%Date{month: month}) do
    cond do
      month in [12, 1, 2] -> :winter
      month in [3, 4, 5] -> :spring
      month in [6, 7, 8] -> :summer
      month in [9, 10, 11] -> :fall
    end
  end

  @doc """
  Returns the school period for a given date.

  Approximations based on typical US school calendar.
  """
  @spec school_period(Date.t()) :: :school_year | :summer_break | :winter_break | :spring_break
  def school_period(%Date{month: month}) when month in [6, 7], do: :summer_break
  def school_period(%Date{month: 8, day: day}) when day < 20, do: :summer_break
  def school_period(%Date{month: 12, day: day}) when day >= 20, do: :winter_break
  def school_period(%Date{month: 1, day: day}) when day <= 3, do: :winter_break
  def school_period(%Date{month: 3, day: day}) when day >= 10 and day <= 20, do: :spring_break
  def school_period(%Date{}), do: :school_year

  @doc """
  Returns holidays within `lookahead_days` of the given date.
  """
  @spec upcoming_holidays(Date.t(), integer()) :: [holiday()]
  def upcoming_holidays(%Date{} = date, lookahead_days \\ 30) do
    years = [date.year, date.year + 1]

    @holidays
    |> Enum.flat_map(&holiday_dates(&1, years))
    |> Enum.filter(&within_window?(&1, date, lookahead_days))
    |> Enum.sort_by(& &1.date, Date)
  end

  defp holiday_dates(holiday, years) do
    Enum.flat_map(years, fn y ->
      case Date.new(y, holiday.month, holiday.day) do
        {:ok, d} -> [Map.put(holiday, :date, d)]
        _ -> []
      end
    end)
  end

  defp within_window?(holiday, reference_date, lookahead_days) do
    diff = Date.diff(holiday.date, reference_date)
    diff >= 0 and diff <= lookahead_days
  end

  @doc """
  Returns contextual triggers relevant to the given date.

  These triggers inform agents about seasonal considerations
  (e.g., back-to-school shopping, holiday planning, tax season).
  """
  @spec contextual_triggers(Date.t()) :: [atom()]
  def contextual_triggers(%Date{month: month}) do
    month_triggers = %{
      1 => [:new_year_planning],
      2 => [],
      3 => [:tax_season],
      4 => [:tax_season],
      5 => [],
      6 => [:summer_activities],
      7 => [:summer_activities],
      8 => [:back_to_school],
      9 => [:back_to_school],
      10 => [:holiday_planning],
      11 => [:holiday_planning],
      12 => [:holiday_season]
    }

    Map.get(month_triggers, month, [])
  end
end
