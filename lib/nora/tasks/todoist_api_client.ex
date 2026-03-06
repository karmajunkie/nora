defmodule Nora.Tasks.TodoistAPIClient do
  @moduledoc """
  Real Todoist REST API client implementation using Req.

  Communicates with the Todoist Sync/REST API v2 to create, update,
  complete, and list tasks. Requires a Todoist API token.
  """

  @behaviour Nora.Tasks.TodoistAPI

  @base_url "https://api.todoist.com/rest/v2"

  @impl true
  @doc "List active tasks from Todoist, optionally filtered."
  @spec list_tasks(String.t(), keyword()) :: {:ok, [map()]} | {:error, term()}
  def list_tasks(api_token, opts \\ []) do
    params = Keyword.take(opts, [:project_id, :filter])

    case Req.get("#{@base_url}/tasks",
           headers: auth_headers(api_token),
           params: params
         ) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        {:ok, body}

      {:ok, %Req.Response{status: status, body: body}} ->
        {:error, {status, body}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @impl true
  @doc "Create a new task in Todoist."
  @spec create_task(String.t(), map()) :: {:ok, map()} | {:error, term()}
  def create_task(api_token, params) do
    case Req.post("#{@base_url}/tasks",
           headers: auth_headers(api_token),
           json: params
         ) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        {:ok, body}

      {:ok, %Req.Response{status: status, body: body}} ->
        {:error, {status, body}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @impl true
  @doc "Update an existing Todoist task."
  @spec update_task(String.t(), String.t(), map()) :: {:ok, map()} | {:error, term()}
  def update_task(api_token, task_id, params) do
    case Req.post("#{@base_url}/tasks/#{task_id}",
           headers: auth_headers(api_token),
           json: params
         ) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        {:ok, body}

      {:ok, %Req.Response{status: status, body: body}} ->
        {:error, {status, body}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @impl true
  @doc "Complete (close) a Todoist task."
  @spec complete_task(String.t(), String.t()) :: :ok | {:error, term()}
  def complete_task(api_token, task_id) do
    case Req.post("#{@base_url}/tasks/#{task_id}/close",
           headers: auth_headers(api_token)
         ) do
      {:ok, %Req.Response{status: 204}} ->
        :ok

      {:ok, %Req.Response{status: status, body: body}} ->
        {:error, {status, body}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp auth_headers(api_token) do
    [{"authorization", "Bearer #{api_token}"}]
  end
end
