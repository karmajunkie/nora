defmodule Nora.Calendar.GoogleCalendarAPI do
  @moduledoc """
  Behaviour for Google Calendar API interactions.

  Defines the contract for creating, updating, deleting, and listing
  events via the Google Calendar REST API. Implementations can be
  swapped via config for testing.
  """

  @type event_params :: map()
  @type event_response :: map()

  @callback list_events(String.t(), DateTime.t(), DateTime.t()) ::
              {:ok, [event_response()]} | {:error, term()}

  @callback create_event(String.t(), event_params()) ::
              {:ok, event_response()} | {:error, term()}

  @callback update_event(String.t(), String.t(), event_params()) ::
              {:ok, event_response()} | {:error, term()}

  @callback delete_event(String.t(), String.t()) ::
              :ok | {:error, term()}
end
