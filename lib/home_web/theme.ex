defmodule HomeWeb.Theme do
  @moduledoc "Loads the persisted appearance preference for HTTP and LiveView requests."

  import Plug.Conn
  import Phoenix.Component, only: [assign_new: 3]

  @themes ["light", "dark"]

  def init(opts), do: opts

  def call(conn, _opts) do
    theme = valid_theme(get_session(conn, :theme))
    assign(conn, :theme, theme)
  end

  def on_mount(:mount_theme, _params, session, socket) do
    theme = valid_theme(session["theme"]) || "light"

    socket =
      socket
      |> assign_new(:theme, fn -> theme end)
      |> Phoenix.LiveView.attach_hook(:theme_sync, :handle_event, fn
        "set_theme", %{"theme" => requested_theme}, socket
        when requested_theme in @themes ->
          {:halt,
           socket
           |> Phoenix.Component.assign(:theme, requested_theme)
           |> Phoenix.LiveView.push_event("set-theme", %{theme: requested_theme})}

        _event, _params, socket ->
          {:cont, socket}
      end)

    {:cont, socket}
  end

  def valid_theme(theme) when theme in @themes, do: theme
  def valid_theme(_theme), do: nil
end
