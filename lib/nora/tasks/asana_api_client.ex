defmodule Nora.Tasks.AsanaAPIClient do
  @moduledoc """
  Real Asana REST API v1 implementation using Req.

  Handles creating, updating, completing, and listing tasks via the
  Asana API. Uses Bearer token authentication.
  """

  @behaviour Nora.Tasks.AsanaAPI

  @base_url "https://app.asana.com/api/1.0"

  @impl true
  @doc "List tasks from Asana."
  @spec list_tasks(String.t(), keyword()) :: {:ok, [map()]} | {:error, term()}
  def list_tasks(api_token, opts \\ []) do
    params =
      opts
      |> Keyword.take([:project, :assignee])
      |> Enum.into(%{})

    case Req.get("#{@base_url}/tasks",
           headers: auth_headers(api_token),
           params: params
         ) do
      {:ok, %Req.Response{status: 200, body: %{"data" => tasks}}} ->
        {:ok, tasks}

      {:ok, %Req.Response{status: status, body: body}} ->
        {:error, {status, body}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @impl true
  @doc "Create a task in Asana."
  @spec create_task(String.t(), map()) :: {:ok, map()} | {:error, term()}
  def create_task(api_token, params) do
    case Req.post("#{@base_url}/tasks",
           headers: auth_headers(api_token),
           json: %{"data" => params}
         ) do
      {:ok, %Req.Response{status: status, body: %{"data" => task}}} when status in [200, 201] ->
        {:ok, task}

      {:ok, %Req.Response{status: status, body: body}} ->
        {:error, {status, body}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @impl true
  @doc "Update a task in Asana."
  @spec update_task(String.t(), String.t(), map()) :: {:ok, map()} | {:error, term()}
  def update_task(api_token, task_gid, params) do
    case Req.put("#{@base_url}/tasks/#{task_gid}",
           headers: auth_headers(api_token),
           json: %{"data" => params}
         ) do
      {:ok, %Req.Response{status: 200, body: %{"data" => task}}} ->
        {:ok, task}

      {:ok, %Req.Response{status: status, body: body}} ->
        {:error, {status, body}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @impl true
  @doc "Mark a task as completed in Asana."
  @spec complete_task(String.t(), String.t()) :: :ok | {:error, term()}
  def complete_task(api_token, task_gid) do
    case Req.put("#{@base_url}/tasks/#{task_gid}",
           headers: auth_headers(api_token),
           json: %{"data" => %{"completed" => true}}
         ) do
      {:ok, %Req.Response{status: 200}} ->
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
