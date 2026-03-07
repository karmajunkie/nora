import Config

# Only in tests, remove the complexity from the password hashing algorithm
config :bcrypt_elixir, :log_rounds, 1

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :nora, Nora.Repo,
  database: Path.expand("../nora_test.db", __DIR__),
  pool_size: 5,
  pool: Ecto.Adapters.SQL.Sandbox

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :nora, NoraWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "SAxF1yD0+jQ0oajT0UglKCsGQcRtPdMcQbDO4RJCERzmgHwk9cgr2PW7+PuLUC9e",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# Disable swoosh API client in tests
config :swoosh, :api_client, false

# Use mock providers in tests — no real external API calls
config :nora, :llm_provider, Nora.LLM.MockProvider
config :nora, :sms_provider, Nora.Channels.MockSMS
config :nora, :transcription_provider, Nora.Channels.MockTranscription
config :nora, :oauth_http, Nora.Accounts.MockOAuthHTTP
config :nora, :google_calendar_api, Nora.Calendar.MockGoogleCalendarAPI
config :nora, :todoist_api, Nora.Tasks.MockTodoistAPI
config :nora, :asana_api, Nora.Tasks.MockAsanaAPI
config :nora, :gmail_api, Nora.Email.MockGmailAPI
config :nora, :weather_api_provider, Nora.Services.MockWeatherAPI
config :nora, :location, %{lat: 40.7128, lon: -74.006}
config :nora, :weather_init_opts, skip_initial_fetch: true

# Disable Oban job processing in tests — we invoke workers manually
config :nora, Oban, testing: :manual
