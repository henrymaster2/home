defmodule HomeWeb.UserLive.Login do
  use HomeWeb, :live_view
  alias Home.Accounts
  alias Home.Accounts.User
  @impl true
  def mount(_params, _session, socket) do
    theme = socket.assigns.theme
    changeset = Accounts.change_user_login(%User{})

    socket =
      assign(socket,
        theme: theme,
        form: to_form(changeset),
        show_password: false
      )

    {:ok, socket}
  end

  @impl true
  def handle_event("restore_theme", %{"theme" => theme}, socket)
      when theme in ["dark", "light"] do
    {:noreply, assign(socket, :theme, theme)}
  end

  @impl true
  def handle_event("toggle_password", _params, socket) do
    {:noreply, assign(socket, show_password: !socket.assigns.show_password)}
  end

  @impl true
  def handle_event("update_password", %{"user" => params}, socket) do
    changeset =
      Accounts.change_user_login(%User{}, params)

    {:noreply, assign(socket, :form, to_form(changeset))}
  end

  @impl true
  # def handle_event("login", %{"user" => user_params}, socket) do
  #   # IO.inspect(user_params, label: "LOGIN PARAMS")
  #   email = user_params["email"]
  #   password = user_params["password"]

  #   case Accounts.get_user_by_email_and_password(email, password) do
  #     nil ->
  #       IO.puts("LOGIN FAILED")
  #       {:noreply, socket}

  #       user ->
  #         IO.inspect(user, label: "LOGIN SUCCESS")
  #         {:noreply, socket}
  #   end
  # end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} full_screen={true}>
      <main
        id="login-page"
        phx-hook="HouseFinder"
        class={[
          "house-finder relative isolate flex min-h-[100svh] items-center justify-center overflow-y-auto px-4 py-8",
          @theme == "dark" && "dark-theme"
        ]}
      >
        <div class="pointer-events-none absolute inset-0 overflow-hidden">
          <div class="absolute -left-32 -top-32 h-80 w-80 rounded-full bg-blue-400/20 blur-3xl"></div>
          <div class="absolute -bottom-40 -right-24 h-96 w-96 rounded-full bg-fuchsia-400/10 dark:bg-orange-400/10 blur-3xl">
          </div>
          <div class="color-veil absolute inset-0"></div>
        </div>
        <div class="relative flex w-full max-w-md flex-col">
          <.link
            navigate="/"
            class={[
              "bottom-nav-glass order-2 mt-5 inline-flex items-center gap-2 rounded-full px-4 py-2 text-sm font-semibold transition hover:-translate-x-0.5 sm:order-1 sm:mb-5 sm:mt-0",
              if(@theme == "dark",
                do: "text-slate-300 hover:text-white",
                else: "text-slate-700 hover:text-slate-950"
              )
            ]}
          >
            <svg
              aria-hidden="true"
              class="h-4 w-4"
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              stroke-width="1.8"
            >
              <path stroke-linecap="round" stroke-linejoin="round" d="m15 18-6-6 6-6M9 12h12" />
            </svg>
            Back to homes
          </.link>

          <section class="glass-panel login-card order-1 rounded-3xl p-6 sm:order-2 sm:p-8">
            <div class="mb-7 text-center">
              <div class={[
                "mx-auto mb-4 flex h-14 w-14 items-center justify-center rounded-2xl border",
                if(@theme == "dark",
                  do: "border-white/10 bg-white/5 text-[#a9cbea]",
                  else: "border-white/60 bg-white/55 text-blue-700"
                )
              ]}>
                <.icon name="hero-home-modern" class="h-7 w-7" />
              </div>
              <p class={[
                "text-xs font-bold uppercase tracking-[0.24em]",
                if(@theme == "dark", do: "text-[#a9cbea]", else: "text-blue-700")
              ]}>
                Welcome back
              </p>
              <h1 class={[
                "mt-2 text-3xl font-bold tracking-tight",
                if(@theme == "dark", do: "text-white", else: "text-slate-900")
              ]}>
                Log in to HOME
              </h1>
              <p class={[
                "mt-2 text-sm",
                if(@theme == "dark", do: "text-[#b5c8dc]", else: "text-slate-600")
              ]}>
                Find your saved homes and manage your bookings.
              </p>
            </div>

            <.form
              for={@form}
              id="login_form"
              action={~p"/users/log_in"}
              method="post"
              phx-change="update_password"
            >
              <.input
                field={@form[:email]}
                type="email"
                placeholder="Email"
                required
                class={[
                  "mt-1 block w-full rounded-xl border px-4 py-3 text-sm outline-none transition focus:ring-4",
                  if(@theme == "dark",
                    do:
                      "border-white/10 bg-[#111c28] text-white placeholder-slate-400 focus:border-[#a9cbea] focus:ring-[#a9cbea]/15",
                    else:
                      "border-blue-200/80 bg-white/65 text-slate-900 placeholder-slate-500 focus:border-blue-500 focus:ring-blue-500/15"
                  )
                ]}
              />
              <!-- custom toggle password visibility -->
              <div>
                <label
                  for={@form[:password].id}
                  class={[
                    "text-sm font-semibold",
                    if(@theme == "dark", do: "text-slate-200", else: "text-slate-700")
                  ]}
                >
                  Password
                </label>
                <div class="relative w-full">
                  <.input
                    field={@form[:password]}
                    type={if @show_password, do: "text", else: "password"}
                    required
                    class={[
                      "mt-1 block w-full rounded-xl border px-4 py-3 pr-12 text-sm outline-none transition focus:ring-4",
                      if(@theme == "dark",
                        do:
                          "border-white/10 bg-[#111c28] text-white placeholder-slate-400 focus:border-[#a9cbea] focus:ring-[#a9cbea]/15",
                        else:
                          "border-blue-200/80 bg-white/65 text-slate-900 placeholder-slate-500 focus:border-blue-500 focus:ring-blue-500/15"
                      )
                    ]}
                  />
                  <button
                    type="button"
                    phx-click="toggle_password"
                    aria-label={if(@show_password, do: "Hide password", else: "Show password")}
                    class={[
                      "absolute right-3 top-1/2 -translate-y-1/2 transition-colors",
                      if(@theme == "dark",
                        do: "text-[#b5c8dc] hover:text-white",
                        else: "text-slate-500 hover:text-slate-900"
                      )
                    ]}
                  >
                    <%= if @show_password do %>
                      <svg
                        xmlns="http://www.w3.org/2000/svg"
                        fill="none"
                        viewBox="0 0 24 24"
                        stroke-width="1.5"
                        stroke="currentColor"
                        class={[
                          "h-5 w-5",
                          if(@theme == "dark", do: "text-slate-300", else: "text-slate-600")
                        ]}
                      >
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          d="M2.036 12.322a1.012 1.012 0 0 1 0-.639C3.423 7.51 7.36 4.5 12 4.5c4.638 0 8.573 3.007 9.963 7.178.07.207.07.431 0 .639C20.577 16.49 16.64 19.5 12 19.5c-4.638 0-8.537-3.007-9.963-7.178Z"
                        />
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          d="M15 12a3 3 0 1 1-6 0 3 3 0 0 1 6 0Z"
                        />
                      </svg>
                    <% else %>
                      <svg
                        xmlns="http://www.w3.org/2000/svg"
                        fill="none"
                        viewBox="0 0 24 24"
                        stroke-width="1.5"
                        stroke="currentColor"
                        class={[
                          "h-5 w-5",
                          if(@theme == "dark", do: "text-slate-300", else: "text-slate-600")
                        ]}
                      >
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          d="M3.98 8.223A10.477 10.477 0 0 0 1.934 12C3.226 16.338 7.244 19.5 12 19.5c.993 0 1.953-.138 2.863-.395M6.228 6.228A10.45 10.45 0 0 1 12 4.5c4.756 0 8.773 3.162 10.065 7.498a10.523 10.523 0 0 1-4.293 5.774M6.228 6.228 3 3m3.228 3.228 3.65 3.65m7.894 7.894L21 21m-3.228-3.65-3.65-3.65m0 0a3 3 0 1 0-4.243-4.243m4.242 4.242L9.88 9.88"
                        />
                      </svg>
                    <% end %>
                  </button>
                </div>
              </div>
              <.button
                type="submit"
                phx-disable-with="Logging in..."
                class="mt-3 w-full rounded-2xl bg-blue-600 px-4 py-3 text-base font-bold text-white shadow-lg shadow-blue-950/15 transition hover:-translate-y-0.5 hover:bg-blue-700 focus-visible:outline-none focus-visible:ring-4 focus-visible:ring-blue-500/30"
              >
                Log in
              </.button>
            </.form>
            <div class={[
              "mt-6 border-t pt-5 text-center text-sm",
              if(@theme == "dark",
                do: "border-white/10 text-[#b5c8dc]",
                else: "border-blue-200/60 text-slate-600"
              )
            ]}>
              Don't have an account?
              <.link
                navigate={~p"/users/register"}
                class={[
                  "ml-1 font-bold hover:underline",
                  if(@theme == "dark", do: "text-[#a9cbea]", else: "text-blue-700")
                ]}
              >
                Register
              </.link>
            </div>
          </section>
        </div>
        <style>
          .house-finder {
            --color-bg: #f3f6fb;
            --color-grid: rgba(35,75,150,0.045);
            --accent-1: #0055ff;
            --accent-2: #ff0099;
            --glass-bg: rgba(255,255,255,0.68);
            --glass-border: rgba(255,255,255,0.82);
            color: #111827;
            background: radial-gradient(ellipse at 50% 0%, rgba(37,99,235,0.07), transparent 55%), var(--color-bg);
          }
          .house-finder.dark-theme {
            --color-bg: #0c1219;
            --color-grid: rgba(157,184,211,0.15);
            --color-text: #f2f6fb;
            --color-text-dim: #b5c8dc;
            --accent-1: #a9cbea;
            --accent-2: #f3a06d;
            --glass-bg: rgba(20,31,44,0.96);
            --glass-bg-strong: rgba(20,31,44,0.99);
            --glass-border: rgba(126,158,190,0.24);
            color: var(--color-text);
            background: var(--color-bg);
          }
          .glass-panel { background: var(--glass-bg); border: 1px solid var(--glass-border); backdrop-filter: blur(24px) saturate(155%); -webkit-backdrop-filter: blur(24px) saturate(155%); box-shadow: 0 18px 48px rgba(34,56,99,0.13), inset 0 1px 0 rgba(255,255,255,0.72); }
          .dark-theme .glass-panel { box-shadow: 0 18px 48px rgba(0,0,0,0.3), inset 0 1px 0 rgba(255,255,255,0.04); }
          .bottom-nav-glass { background: color-mix(in srgb, var(--glass-bg) 92%, transparent); border: 1px solid var(--glass-border); backdrop-filter: blur(24px) saturate(170%); -webkit-backdrop-filter: blur(24px) saturate(170%); }
          .color-veil { background: linear-gradient(135deg, color-mix(in srgb, var(--accent-1) 7%, transparent), transparent 52%, color-mix(in srgb, var(--accent-2) 6%, transparent)); mix-blend-mode: soft-light; }
          .login-card { width: 100%; }
        </style>
      </main>
    </Layouts.app>
    """
  end
end
