defmodule Nora.Email.GmailAPI do
  @moduledoc """
  Behaviour for Gmail API interactions.

  Defines the contract for listing and fetching email messages via
  the Gmail REST API. Implementations can be swapped via config
  for testing.
  """

  @type message_summary :: %{String.t() => term()}
  @type message_detail :: %{String.t() => term()}

  @doc "List message IDs matching the given query."
  @callback list_messages(String.t(), keyword()) ::
              {:ok, [message_summary()]} | {:error, term()}

  @doc "Fetch full message details by ID."
  @callback get_message(String.t(), String.t()) ::
              {:ok, message_detail()} | {:error, term()}
end
