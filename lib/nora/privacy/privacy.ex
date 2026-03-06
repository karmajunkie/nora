defmodule Nora.Privacy do
  @moduledoc """
  Context module for managing privacy rules.

  Provides CRUD operations for per-user privacy rule overrides.
  """

  import Ecto.Query

  alias Nora.Privacy.Rule
  alias Nora.Repo

  @doc """
  List all custom privacy rules for a user.
  """
  @spec list_rules_for_user(integer()) :: [Rule.t()]
  def list_rules_for_user(user_id) do
    Rule
    |> where(user_id: ^user_id)
    |> order_by(:data_type)
    |> Repo.all()
  end

  @doc """
  Get a specific privacy rule for a user and data type.

  Returns `nil` if no custom rule exists.
  """
  @spec get_rule(integer(), String.t()) :: Rule.t() | nil
  def get_rule(user_id, data_type) do
    Rule
    |> where(user_id: ^user_id, data_type: ^data_type)
    |> Repo.one()
  end

  @doc """
  Create or update a privacy rule for a user.

  If a rule already exists for the user + data_type, it is updated.
  """
  @spec upsert_rule(integer(), String.t(), atom()) ::
          {:ok, Rule.t()} | {:error, Ecto.Changeset.t()}
  def upsert_rule(user_id, data_type, tier) do
    tier_str = if is_atom(tier), do: Atom.to_string(tier), else: tier

    case get_rule(user_id, data_type) do
      nil ->
        %Rule{}
        |> Rule.changeset(%{user_id: user_id, data_type: data_type, tier: tier_str})
        |> Repo.insert()

      existing ->
        existing
        |> Rule.changeset(%{tier: tier_str})
        |> Repo.update()
    end
  end

  @doc """
  Delete a privacy rule for a user and data type.

  Returns `:ok` regardless of whether the rule existed.
  """
  @spec delete_rule(integer(), String.t()) :: :ok
  def delete_rule(user_id, data_type) do
    Rule
    |> where(user_id: ^user_id, data_type: ^data_type)
    |> Repo.delete_all()

    :ok
  end
end
