defmodule Nora.Orchestrator.Orchestrator do
  @moduledoc """
  The central Orchestrator GenServer.

  Receives all inbound messages, identifies the user, parses intent via
  the LLM provider, maintains per-user conversation context in ETS, and
  returns a structured response. For Layer 1, it parses intent and responds
  conversationally (no agent execution yet).
  """

  use GenServer

  alias Nora.Config
  alias Nora.LLM
  alias Nora.Orchestrator.{Intent, Response, Router}
  alias Nora.Privacy.Engine, as: PrivacyEngine

  require Logger

  @default_max_context 20
  @low_confidence_threshold 0.5

  # ── Public API ──────────────────────────────────────────────

  @doc """
  Start the Orchestrator GenServer.

  ## Options

    * `:name` - The process name (default: `__MODULE__`)
    * `:ets_table` - The ETS table name for conversation context (default: `:orchestrator_context`)
    * `:max_context` - Maximum number of context entries per user (default: 20)
  """
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  @doc """
  Process an inbound message from a user.

  Parses intent via the LLM, maintains conversation context, and returns
  a `%Response{}` with the assistant's reply and parsed intent.
  """
  @spec process_message(GenServer.server(), integer(), String.t(), atom()) ::
          {:ok, Response.t()}
  def process_message(server \\ __MODULE__, user_id, text, channel) do
    GenServer.call(server, {:process_message, user_id, text, channel})
  end

  # ── Callbacks ───────────────────────────────────────────────

  @impl true
  def init(opts) do
    table_name = Keyword.get(opts, :ets_table, :orchestrator_context)
    max_context = Keyword.get(opts, :max_context, @default_max_context)

    table = :ets.new(table_name, [:set, :private])

    state = %{
      context_table: table,
      max_context: max_context
    }

    {:ok, state}
  end

  @impl true
  def handle_call({:process_message, user_id, text, _channel}, _from, state) do
    response = do_process_message(user_id, text, state)
    {:reply, {:ok, response}, state}
  end

  # ── Private ─────────────────────────────────────────────────

  defp do_process_message(user_id, text, state) do
    context = get_context(state.context_table, user_id)

    case LLM.parse_intent(text) do
      {:ok, %Intent{} = intent} ->
        response = maybe_route_to_agent(intent, user_id, text, context, state)
        update_context(state, user_id, text, response.text)
        response

      {:error, reason} ->
        Logger.warning("LLM parse_intent failed: #{inspect(reason)}")
        fallback_response()
    end
  end

  defp maybe_route_to_agent(intent, user_id, text, context, _state) do
    if should_route?(intent) do
      route_to_agent(intent, user_id)
    else
      reply = generate_reply(text, intent, context)
      filtered_reply = PrivacyEngine.filter_response(reply, user_id, user_id)

      %Response{
        text: filtered_reply,
        intent: intent,
        suggested_actions: []
      }
    end
  end

  defp should_route?(%Intent{context_needed: true}), do: false
  defp should_route?(%Intent{confidence: c}) when c < @low_confidence_threshold, do: false

  defp should_route?(%Intent{domain: domain}) do
    Map.has_key?(Router.available_agents(), domain)
  end

  defp route_to_agent(intent, user_id) do
    case Router.route(intent, user_id) do
      {:ok, response} ->
        response

      {:error, :not_routable} ->
        %Response{
          text: fallback_text(),
          intent: intent,
          suggested_actions: []
        }
    end
  end

  defp generate_reply(text, intent, context) do
    opts = build_chat_opts(intent, context)

    case LLM.chat(text, opts) do
      {:ok, reply} ->
        reply

      {:error, reason} ->
        Logger.warning("LLM chat failed: #{inspect(reason)}")
        fallback_text()
    end
  end

  defp build_chat_opts(intent, context) do
    system_prompt = build_system_prompt(intent)

    [
      system_prompt: system_prompt,
      context: context
    ]
  end

  defp build_system_prompt(%Intent{confidence: confidence, context_needed: context_needed})
       when confidence < @low_confidence_threshold or context_needed do
    personality = Config.personality()
    name = Config.assistant_name()
    base = Map.get(personality, :system_prompt, "You are #{name}, a helpful assistant.")

    base <>
      "\n\nThe user's intent is unclear. Please ask a clarifying question to understand what they need."
  end

  defp build_system_prompt(_intent) do
    personality = Config.personality()
    name = Config.assistant_name()
    Map.get(personality, :system_prompt, "You are #{name}, a helpful assistant.")
  end

  defp get_context(table, user_id) do
    case :ets.lookup(table, user_id) do
      [{^user_id, context}] -> context
      [] -> []
    end
  end

  defp update_context(state, user_id, user_text, assistant_reply) do
    current = get_context(state.context_table, user_id)

    new_context =
      (current ++
         [%{role: :user, content: user_text}, %{role: :assistant, content: assistant_reply}])
      |> Enum.take(-state.max_context)

    :ets.insert(state.context_table, {user_id, new_context})
  end

  defp fallback_response do
    %Response{
      text: fallback_text(),
      intent: nil,
      suggested_actions: []
    }
  end

  defp fallback_text do
    name = Config.assistant_name()
    "I'm having a bit of trouble right now. Could you try again in a moment? — #{name}"
  end
end
