defmodule HomeWeb.GoogleAuthController do
  use HomeWeb, :controller

  alias Assent.Strategy.Google
  alias HomeWeb.UserAuth
  alias Home.Accounts

  def request(conn, _params) do
    case Google.authorize_url(google_config(conn)) do
      {:ok, %{url: url, session_params: session_params}} ->
        conn
        |> put_session(:google_session_params, session_params)
        |> redirect(external: url)

      {:error, reason} ->
        auth_error(conn, reason)
    end
  end

  def callback(conn, params) do
    case get_session(conn, :google_session_params) do
      nil ->
        auth_error(conn, :missing_oauth_session)

      session_params ->
        config =
          google_config(conn)
          |> Keyword.put(:session_params, session_params)

        case Google.callback(config, params) do
          {:ok, %{user: google_user}} ->
            case Accounts.find_or_create_google_user(google_user) do
              {:ok, user} ->
                conn
                |> delete_session(:google_session_params)
                |> put_flash(:info, "Successfully signed in with Google!")
                |> UserAuth.log_in_user(user, %{})

              {:error, reason} ->
                auth_error(conn, reason)
            end

          {:error, reason} ->
            auth_error(conn, reason)
        end
    end
  end

  defp google_config(_conn) do
    oauth = Application.fetch_env!(:home, :google_oauth)

    [
      client_id: Keyword.fetch!(oauth, :client_id),
      client_secret: Keyword.fetch!(oauth, :client_secret),
      redirect_uri: url(~p"/auth/google/callback")
    ]
  end

  defp auth_error(conn, reason) do
    IO.inspect(reason, label: "GOOGLE AUTHENTICATION ERROR")

    conn
    |> delete_session(:google_session_params)
    |> put_flash(:error, "Unable to sign in with Google. Please try again.")
    |> redirect(to: ~p"/profile")
  end
end
