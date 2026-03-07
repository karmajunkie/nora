defmodule Nora.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      NoraWeb.Telemetry,
      Nora.Repo,
      {Ecto.Migrator,
       repos: Application.fetch_env!(:nora, :ecto_repos), skip: skip_migrations?()},
      {DNSCluster, query: Application.get_env(:nora, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Nora.PubSub},
      {Oban, Application.fetch_env!(:nora, Oban)},
      # Domain agents and orchestrator
      Nora.Approval.Manager,
      Nora.Email.SenderCache,
      Nora.Calendar.Agent,
      Nora.Tasks.Agent,
      Nora.Email.Agent,
      Nora.Family.Agent,
      Nora.Meals.Agent,
      Nora.Health.Agent,
      Nora.Finance.Agent,
      Nora.Social.Agent,
      Nora.Routines.Agent,
      Nora.Intelligence.LearningEngine,
      {Nora.Services.Weather, Application.get_env(:nora, :weather_init_opts, [])},
      Nora.Orchestrator.Orchestrator,
      # Start to serve requests, typically the last entry
      NoraWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Nora.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    NoraWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  defp skip_migrations? do
    # By default, sqlite migrations are run when using a release
    System.get_env("RELEASE_NAME") == nil
  end
end
