defmodule HomeWeb.ThemeController do
  use HomeWeb, :controller

  def update(conn, %{"theme" => theme}) when theme in ["light", "dark"] do
    conn
    |> put_session(:theme, theme)
    |> send_resp(:no_content, "")
  end

  def update(conn, _params), do: send_resp(conn, :unprocessable_entity, "Invalid theme")
end
