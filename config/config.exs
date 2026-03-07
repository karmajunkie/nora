# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :nora, :scopes,
  user: [
    default: true,
    module: Nora.Accounts.Scope,
    assign_key: :current_scope,
    access_path: [:user, :id],
    schema_key: :user_id,
    schema_type: :id,
    schema_table: :users,
    test_data_fixture: Nora.AccountsFixtures,
    test_setup_helper: :register_and_log_in_user
  ]

config :nora,
  ecto_repos: [Nora.Repo],
  generators: [timestamp_type: :utc_datetime],
  assistant_name: "Nora",
  personality: %{
    tone: :warm,
    humor: :light,
    verbosity: :concise,
    emoji_usage: :moderate,
    system_prompt: "You are Nora, a warm and efficient family assistant."
  }

# Configure the endpoint
config :nora, NoraWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: NoraWeb.ErrorHTML, json: NoraWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Nora.PubSub,
  live_view: [signing_salt: "uHL4/yRP"]

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  nora: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.1.12",
  nora: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__)
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Configures Swoosh for email delivery
config :nora, Nora.Mailer, adapter: Swoosh.Adapters.Local

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Weather API configuration
config :nora, :weather_api_provider, Nora.Services.OpenWeatherMap
config :nora, :location, %{lat: 0.0, lon: 0.0}
config :nora, :openweathermap_api_key, ""

# Transcription configuration
config :nora, :transcription_provider, Nora.Channels.Transcription.OpenAI
config :nora, :whisper_model, "base"

# OAuth encryption key for encrypting tokens at rest
# In production, set via environment variable
config :nora, :oauth_encryption_key, :crypto.strong_rand_bytes(32)

# Google OAuth config (override in prod with real values)
config :nora, :google_oauth,
  client_id: "",
  client_secret: ""

# Configure Oban for background job processing
config :nora, Oban,
  engine: Oban.Engines.Lite,
  repo: Nora.Repo,
  queues: [
    default: 10,
    approvals: 5,
    calendar: 5,
    tasks: 5,
    email: 5,
    briefing: 5,
    life_admin: 5,
    health: 5,
    routines: 5,
    intelligence: 5
  ]

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
