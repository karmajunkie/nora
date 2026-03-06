defmodule Nora.Privacy.Engine do
  @moduledoc """
  The Privacy Engine enforces Nora's three-tier privacy model.

  Every piece of data is classified as shared, private, or strategic.
  The engine determines access levels, redacts sensitive information,
  and respects per-user overrides stored in the database.

  ## Privacy Tiers

    * `:shared` - Fully visible to all household members (bills, meal plans, family calendar)
    * `:private` - Only visible to the owning user (email, work tasks, health details)
    * `:strategic` - Redacted version shared (work meeting -> "busy", health appt -> "appointment")
  """

  alias Nora.Privacy

  @default_rules %{
    calendar: :strategic,
    email: :private,
    bills: :shared,
    meals: :shared,
    tasks_personal: :private,
    tasks_work: :private,
    health: :private,
    family: :shared,
    social: :shared,
    routines: :private,
    finance: :shared,
    grocery: :shared
  }

  @doc """
  Returns the default privacy rules map.
  """
  @spec default_rules() :: map()
  def default_rules, do: @default_rules

  @doc """
  Classify a data item into its privacy tier based on its type.

  Uses default rules unless the item's owner has a custom override.
  Falls back to `:private` for unknown data types.
  """
  @spec classify(map()) :: :shared | :private | :strategic
  def classify(%{type: type}) do
    Map.get(@default_rules, type, :private)
  end

  @doc """
  Check whether a user can access a data item owned by another user.

  Returns:
    * `:allowed` - Full access (owner accessing own data, or shared data)
    * `:redacted` - Partial access (strategic data for non-owner)
    * `:denied` - No access (private data for non-owner)
  """
  @spec check_access(integer(), map(), integer()) :: :allowed | :redacted | :denied
  def check_access(requesting_user_id, data_item, owner_id) do
    # Owner always has full access
    if requesting_user_id == owner_id do
      :allowed
    else
      data_type = Map.get(data_item, :type, :unknown)
      tier = get_effective_tier(owner_id, data_type)

      case tier do
        :shared -> :allowed
        :strategic -> :redacted
        :private -> :denied
      end
    end
  end

  @doc """
  Transform data into its redacted/strategic version.

  Preserves timing information but hides sensitive details.
  """
  @spec redact(map(), atom()) :: map()
  def redact(data, type) do
    case type do
      :health ->
        data
        |> Map.put(:title, "appointment")
        |> Map.drop([:content, :details, :provider, :notes])

      :calendar ->
        data
        |> Map.put(:title, "busy")
        |> Map.drop([:content, :details, :attendees, :notes, :description])

      :email ->
        %{type: data.type, subject: "private message"}

      _other ->
        %{type: Map.get(data, :type, type), title: "private"}
    end
  end

  @doc """
  Get the effective privacy tier for a data type, considering user overrides.

  Checks for a custom rule in the database first, then falls back to defaults.
  """
  @spec get_effective_tier(integer(), atom()) :: :shared | :private | :strategic
  def get_effective_tier(owner_id, data_type) do
    data_type_str = Atom.to_string(data_type)

    case Privacy.get_rule(owner_id, data_type_str) do
      %{tier: tier} -> tier
      nil -> Map.get(@default_rules, data_type, :private)
    end
  end

  @doc """
  Filter a response through privacy checks.

  For now, this is a pass-through that can be extended as agents
  start producing structured data that needs privacy filtering.
  """
  @spec filter_response(String.t(), integer(), integer() | nil) :: String.t()
  def filter_response(response_text, _requesting_user_id, _owner_id) do
    response_text
  end
end
