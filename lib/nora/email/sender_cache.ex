defmodule Nora.Email.SenderCache do
  @moduledoc """
  ETS-based cache for email sender classifications.

  Caches known sender classifications so repeat senders skip LLM
  analysis. Entries are keyed by `{user_id, email_address}` and
  store the classified tier.
  """

  use GenServer

  @table_name :email_sender_cache

  # ── Public API ──────────────────────────────────────────────

  @doc "Start the SenderCache GenServer."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Look up a cached sender classification.

  Returns `{:ok, tier}` if found, `:miss` if not cached.
  """
  @spec get(integer(), String.t()) :: {:ok, atom()} | :miss
  def get(user_id, email_address) do
    case :ets.lookup(@table_name, {user_id, email_address}) do
      [{_key, tier}] -> {:ok, tier}
      [] -> :miss
    end
  end

  @doc """
  Cache a sender classification.

  Stores the tier for the given user_id and email_address.
  """
  @spec put(integer(), String.t(), atom()) :: :ok
  def put(user_id, email_address, tier) do
    :ets.insert(@table_name, {{user_id, email_address}, tier})
    :ok
  end

  @doc """
  Remove a cached sender classification.
  """
  @spec delete(integer(), String.t()) :: :ok
  def delete(user_id, email_address) do
    :ets.delete(@table_name, {user_id, email_address})
    :ok
  end

  @doc """
  Clear all cached classifications.
  """
  @spec clear() :: :ok
  def clear do
    :ets.delete_all_objects(@table_name)
    :ok
  end

  # ── Callbacks ───────────────────────────────────────────────

  @impl true
  def init(_opts) do
    table = :ets.new(@table_name, [:named_table, :set, :public, read_concurrency: true])
    {:ok, %{table: table}}
  end
end
