defmodule Nora.Tasks.AsanaAPI do
  @moduledoc """
  Behaviour for Asana REST API interactions.

  Defines the contract for creating, completing, updating, and listing
  tasks via the Asana API. Implementations can be swapped via config
  for testing.
  """

  @type task_params :: map()
  @type task_response :: map()

  @callback list_tasks(String.t(), keyword()) ::
              {:ok, [task_response()]} | {:error, term()}

  @callback create_task(String.t(), task_params()) ::
              {:ok, task_response()} | {:error, term()}

  @callback update_task(String.t(), String.t(), task_params()) ::
              {:ok, task_response()} | {:error, term()}

  @callback complete_task(String.t(), String.t()) ::
              :ok | {:error, term()}
end
