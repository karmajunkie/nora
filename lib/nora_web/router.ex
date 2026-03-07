defmodule NoraWeb.Router do
  use NoraWeb, :router

  import NoraWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {NoraWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :api_auth do
    plug NoraWeb.Plugs.APIAuth
    plug NoraWeb.Plugs.RateLimiter
  end

  scope "/", NoraWeb do
    pipe_through :browser

    get "/", PageController, :home
    live "/setup", SetupWizardLive
    live "/dashboard/home", HomeDashboardLive
  end

  scope "/api", NoraWeb.API do
    pipe_through [:api, :api_auth]

    post "/messages", MessageController, :create
    post "/messages/audio", MessageController, :create_audio
  end

  scope "/webhooks", NoraWeb.Webhooks do
    pipe_through :api

    post "/twilio", TwilioController, :create
  end

  # Enable LiveDashboard in development
  if Application.compile_env(:nora, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: NoraWeb.Telemetry
    end
  end

  ## Authentication routes

  scope "/", NoraWeb do
    pipe_through [:browser, :redirect_if_user_is_authenticated]

    get "/users/register", UserRegistrationController, :new
    post "/users/register", UserRegistrationController, :create
  end

  scope "/", NoraWeb do
    pipe_through [:browser, :require_authenticated_user]

    live "/dashboard", DashboardLive

    get "/users/settings", UserSettingsController, :edit
    put "/users/settings", UserSettingsController, :update
    get "/users/settings/confirm-email/:token", UserSettingsController, :confirm_email

    get "/oauth/:provider/authorize", OAuthController, :authorize
    get "/oauth/:provider/callback", OAuthController, :callback
  end

  scope "/", NoraWeb do
    pipe_through [:browser]

    get "/users/log-in", UserSessionController, :new
    get "/users/log-in/:token", UserSessionController, :confirm
    post "/users/log-in", UserSessionController, :create
    delete "/users/log-out", UserSessionController, :delete
  end
end
