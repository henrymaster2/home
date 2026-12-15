defmodule HomeWeb.Router do
  use HomeWeb, :router

  import HomeWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug HomeWeb.Theme
    plug :fetch_live_flash
    plug :put_root_layout, html: {HomeWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", HomeWeb do
    pipe_through :browser
    # live "/admin", Admin.DashboardLive
    # live "/admin/property", Admin.PropertyLive
    # live "/admin/bookings", Admin.BookingsLive
    live "/admin/notifications", Admin.Notifications
    live "/profile", ProfileLive
    live "/housedetail", HouseDetailLive
    post "/users/log_in", UserSessionController, :create
    delete "/users/log_out", UserSessionController, :delete
    live "/pass", Text.Pass
    post "/theme", ThemeController, :update
    get "/auth/google", GoogleAuthController, :request
    get "/auth/google/callback", GoogleAuthController, :callback
  end

  # Other scopes may use custom stacks.
  # scope "/api", HomeWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:home, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: HomeWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", HomeWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :require_authenticated_user,
      on_mount: [
        {HomeWeb.Theme, :mount_theme},
        {HomeWeb.UserAuth, :require_authenticated}
      ] do
      # Admin pages
      live "/admin", Admin.DashboardLive
      live "/admin/lite", Text.Lite
      live "/admin/bookings", Admin.BookingsLive
      live "/admin/property", Admin.PropertyLive
      live "/home", Lite.DashboardLive
      live "/verify", Verify.Text
      live "/landlords", Lite.Landlords
      live "/house", Ownerdash, :index
      # settings
      live "/users/settings", UserLive.Settings, :edit
      live "/users/settings/confirm-email/:token", UserLive.Settings, :confirm_email
    end

    post "/users/update-password", UserSessionController, :update_password
  end

  scope "/", HomeWeb do
    pipe_through [:browser]

    live_session :current_user,
      on_mount: [
        {HomeWeb.Theme, :mount_theme},
        {HomeWeb.UserAuth, :mount_current_scope}
      ] do
      live "/", Text.Test, :index
      live "/settings", Text.Settings
      live "/client", Text.Client, :index
      live "/users/register", UserLive.Registration, :new
      live "/users/log-in", UserLive.Login, :new
      live "/users/log-in/:token", UserLive.Confirmation, :new
      live "/verification", Lite.Register
      live "/process", Process.Text
      live "/test-house", Text.Test
      live "/test", Text.Test
    end

    post "/users/log-in", UserSessionController, :create
    delete "/users/log-out", UserSessionController, :delete
  end
end
