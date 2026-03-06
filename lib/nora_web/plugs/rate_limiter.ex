defmodule NoraWeb.Plugs.RateLimiter do
  @moduledoc """
  Simple ETS-based per-user rate limiter plug.

  Tracks request counts per user within a sliding time window. Returns
  a 429 JSON error when the limit is exceeded.

  ## Options

    * `:max_requests` - Maximum requests per window (default: 30)
    * `:window_ms` - Window duration in milliseconds (default: 60_000)
    * `:table` - ETS table name (default: `:api_rate_limiter`)
  """

  import Plug.Conn

  @behaviour Plug

  @default_max_requests 30
  @default_window_ms 60_000
  @default_table :api_rate_limiter

  @impl true
  def init(opts) do
    table = Keyword.get(opts, :table, @default_table)

    if :ets.whereis(table) == :undefined do
      :ets.new(table, [:set, :public, :named_table])
    end

    %{
      max_requests: Keyword.get(opts, :max_requests, @default_max_requests),
      window_ms: Keyword.get(opts, :window_ms, @default_window_ms),
      table: table
    }
  end

  @impl true
  @spec call(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def call(conn, opts) do
    case conn.assigns[:api_user] do
      nil ->
        conn

      user ->
        if allowed?(user.id, opts) do
          conn
        else
          conn
          |> put_resp_content_type("application/json")
          |> send_resp(429, Jason.encode!(%{error: "rate_limited"}))
          |> halt()
        end
    end
  end

  defp allowed?(user_id, %{table: table, max_requests: max, window_ms: window_ms}) do
    now = System.monotonic_time(:millisecond)
    key = {:rate, user_id}

    case :ets.lookup(table, key) do
      [{^key, _count, window_start}] when now - window_start > window_ms ->
        :ets.insert(table, {key, 1, now})
        true

      [{^key, count, window_start}] when count < max ->
        :ets.insert(table, {key, count + 1, window_start})
        true

      [{^key, _count, _window_start}] ->
        false

      [] ->
        :ets.insert(table, {key, 1, now})
        true
    end
  end
end
