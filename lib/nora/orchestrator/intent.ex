defmodule Nora.Orchestrator.Intent do
  @moduledoc """
  Struct representing a parsed user intent.

  The LLM provider parses free-text user messages into this struct,
  which the Orchestrator uses to route to the appropriate domain agent.
  """

  @type t :: %__MODULE__{
          domain: atom(),
          action: atom(),
          entities: map(),
          confidence: float(),
          target_user: integer() | nil,
          context_needed: boolean(),
          raw_text: String.t() | nil
        }

  defstruct domain: :unknown,
            action: :unknown,
            entities: %{},
            confidence: 0.0,
            target_user: nil,
            context_needed: false,
            raw_text: nil

  @doc """
  Create a new Intent from a map of attributes.

  Merges the given attributes with the struct defaults.
  """
  @spec new(map()) :: t()
  def new(attrs) when is_map(attrs) do
    struct(__MODULE__, attrs)
  end
end
