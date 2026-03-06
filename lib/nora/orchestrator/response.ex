defmodule Nora.Orchestrator.Response do
  @moduledoc """
  Struct representing the Orchestrator's response to a user message.

  Contains the text reply, the parsed intent, whether an approval
  is pending, and any suggested follow-up actions.
  """

  alias Nora.Orchestrator.Intent

  @type t :: %__MODULE__{
          text: String.t() | nil,
          intent: Intent.t() | nil,
          approval_pending: boolean(),
          suggested_actions: [String.t()]
        }

  defstruct text: nil,
            intent: nil,
            approval_pending: false,
            suggested_actions: []

  @doc """
  Create a new Response from a map of attributes.

  Merges the given attributes with the struct defaults.
  """
  @spec new(map()) :: t()
  def new(attrs) when is_map(attrs) do
    struct(__MODULE__, attrs)
  end
end
