defmodule HomeWeb.Text.Pass do
  use HomeWeb, :live_view
  alias Home.Accounts

  @password_setup_salt "landlord-password-setup"

  @impl true
  def mount(params, _session, socket) do
    landlord = verified_landlord_from_params(params)
    verified? = not is_nil(landlord)

    {:ok,
     socket
     |> assign(:theme, "dark")
     |> assign(:show_password, false)
     |> assign(:password, nil)
     |> assign(:show_confirmation, false)
     |> assign(:confirm_password, nil)
     |> assign(:landlord, landlord)
     |> assign(:verified?, verified?)
     |> assign(:landlord_name, if(landlord, do: landlord.names, else: nil))
     |> assign(:landlord_email, if(landlord, do: landlord.email, else: nil))}
  end

  defp verified_landlord_from_params(params) do
    token = params["token"]

    with true <- is_binary(token),
         {:ok, landlord_id} <-
           Phoenix.Token.verify(HomeWeb.Endpoint, @password_setup_salt, token, max_age: 86_400),
         %{} = landlord <- Accounts.get_landlord_with_documents(landlord_id),
         true <- landlord.verification_status == "approved" do
      landlord
    else
      _ -> nil
    end
  end

  @impl true
  def handle_event("validate", params, socket) do
    {:noreply,
     socket
     |> assign(:password, params["password"])
     |> assign(:confirm_password, params["confirm_password"])}
  end

  @impl true
  def handle_event("toggle_theme", _, socket) do
    theme = if socket.assigns.theme == "dark", do: "light", else: "dark"

    {:noreply,
     socket
     |> assign(:theme, theme)
     |> push_event("set_global_theme", %{theme: theme})}
  end

  @impl true
  def handle_event("restore_theme", %{"theme" => theme}, socket)
      when theme in ["dark", "light"] do
    {:noreply, assign(socket, :theme, theme)}
  end

  @impl true
  def handle_event("toggle_password", _, socket) do
    {:noreply, update(socket, :show_password, &(!&1))}
  end

  @impl true
  def handle_event("toggle_confirmation", _, socket) do
    {:noreply, update(socket, :show_confirmation, &(!&1))}
  end

  ########
  # saves the password to the databasue under users table
  ########
  @impl true
  def handle_event("save_password", params, socket) do
    attrs = %{
      "password" => params["password"],
      "password_confirmation" => params["password_confirmation"] || params["confirm_password"]
    }

    case Accounts.set_verified_landlord_password(socket.assigns.landlord, attrs) do
      {:ok, _user} ->
        {:noreply,
         socket
         |> put_flash(:info, "Password set successfully. You can now log in.")
         |> push_navigate(to: ~p"/house")}

      {:error, :not_verified} ->
        {:noreply, put_flash(socket, :error, "Only verified landlords can set a password.")}

      {:error, :user_not_found} ->
        {:noreply, put_flash(socket, :error, "User account was not found.")}

      {:error, %Ecto.Changeset{} = changeset} ->
        error_msg =
          changeset.errors
          |> Enum.map_join(", ", fn {_field, {msg, _opts}} -> msg end)

        {:noreply, put_flash(socket, :error, error_msg)}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div
      id="landlord-pass"
      phx-hook="HouseFinder"
      data-theme={@theme}
      class="pass-page min-h-dvh flex flex-col"
    >
      <link rel="preconnect" href="https://fonts.googleapis.com" />
      <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin="anonymous" />
      <link
        href="https://fonts.googleapis.com/css2?family=Lora:wght@500;600;700&family=Inter:wght@400;500;600;700&display=swap"
        rel="stylesheet"
      />

      <style>
        :root {
          --bg: #F1F4F9;
          --bg-grid: #DFE6F0;
          --panel: #FFFFFF;
          --panel-alt: #F7F9FC;
          --ink: #142030;
          --ink-dim: #5A6B80;
          --ink-faint: #94A2B5;
          --border: #DCE3EC;
          --accent: #1D4ED8;
          --accent-soft: #E6EDFB;
          --accent-ink: #FFFFFF;
          --gold: #9A6B12;
          --gold-soft: #FBF0DA;
          --success: #16865B;
          --success-soft: #E5F6ED;
          --shadow: 0 18px 45px -18px rgba(20,32,48,0.22);
        }

        [data-theme="dark"] {
          --bg: #0B1220;
          --bg-grid: #131C2C;
          --panel: #141E2F;
          --panel-alt: #101827;
          --ink: #E3EAF5;
          --ink-dim: #93A3BA;
          --ink-faint: #5D6E85;
          --border: #253248;
          --accent: #6AA6F5;
          --accent-soft: #17263F;
          --accent-ink: #0B1220;
          --gold: #D9A94C;
          --gold-soft: #2A2214;
          --success: #55C99A;
          --success-soft: #142D29;
          --shadow: 0 18px 45px -18px rgba(0,0,0,0.6);
        }

        .pass-page {
          background: var(--bg);
          color: var(--ink);
          font-family: 'Inter', sans-serif;
          transition: background .3s ease, color .3s ease;
        }

        .pass-background {
          background-image: radial-gradient(var(--bg-grid) 1px, transparent 1px);
          background-size: 22px 22px;
        }

        .font-serif-display { font-family: 'Lora', serif; }
        .pass-card {
          background: var(--panel);
          border: 1px solid var(--border);
          box-shadow: var(--shadow);
        }
        .ink { color: var(--ink); }
        .ink-dim { color: var(--ink-dim); }
        .ink-faint { color: var(--ink-faint); }
        .border-token { border-color: var(--border); }
        .text-gold { color: var(--gold); }
        .text-accent { color: var(--accent); }
        .bg-accent { background: var(--accent); }
        .bg-accent-soft { background: var(--accent-soft); }
        .text-success { color: var(--success); }
        .bg-success-soft { background: var(--success-soft); }

        .pass-input {
          background: var(--panel-alt);
          border: 1px solid var(--border);
          color: var(--ink);
          transition: border-color .2s ease, box-shadow .2s ease;
        }

        .pass-input::placeholder { color: var(--ink-faint); }

        .pass-input:focus {
          outline: none;
          border-color: var(--accent);
          box-shadow: 0 0 0 3px var(--accent-soft);
        }

        .btn-primary {
          background: var(--accent);
          color: var(--accent-ink);
          transition: all .2s ease;
        }

        .btn-primary:hover:not(:disabled) { filter: brightness(1.08); }

        .btn-ghost {
          background: var(--panel);
          color: var(--ink);
          border: 1px solid var(--border);
          transition: all .2s ease;
        }

        .btn-ghost:hover { background: var(--panel-alt); }

        .status-card {
          background: var(--success-soft);
          border: 1px solid color-mix(in srgb, var(--success) 30%, transparent);
        }
      </style>

      <div class="pass-background flex-1 flex flex-col justify-between">
        <%!-- Top Navigation --%>
        <header class="w-full border-b border-token">
          <div class="max-w-6xl mx-auto px-4 sm:px-6 py-2.5 flex items-center justify-between gap-3">
            <div class="flex items-center gap-2.5 min-w-0">
              <div class="w-9 h-9 rounded-xl bg-accent-soft flex items-center justify-center shrink-0">
                <svg
                  xmlns="http://www.w3.org/2000/svg"
                  fill="none"
                  viewBox="0 0 24 24"
                  stroke-width="1.5"
                  stroke="currentColor"
                  class="size-6"
                >
                  <path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    d="m2.25 12 8.954-8.955c.44-.439 1.152-.439 1.591 0L21.75 12M4.5 9.75v10.125c0 .621.504 1.125 1.125 1.125H9.75v-4.875c0-.621.504-1.125 1.125-1.125h2.25c.621 0 1.125.504 1.125 1.125V21h4.125c.621 0 1.125-.504 1.125-1.125V9.75M8.25 21h8.25"
                  />
                </svg>
              </div>

              <div class="min-w-0">
                <p class="font-serif-display font-bold text-base ink leading-tight">Home.</p>
                <p class="text-[9px] ink-faint uppercase tracking-[0.15em]">
                  Property management
                </p>
              </div>
            </div>

            <button
              type="button"
              phx-click="toggle_theme"
              class="btn-ghost rounded-full w-9 h-9 flex items-center justify-center shrink-0 cursor-pointer"
              title="Toggle appearance"
              aria-label="Toggle light and dark mode"
            >
              <%= if @theme == "dark" do %>
                <svg
                  xmlns="http://www.w3.org/2000/svg"
                  fill="none"
                  viewBox="0 0 24 24"
                  stroke-width="1.5"
                  stroke="currentColor"
                  class="size-6"
                >
                  <path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    d="M12 3v2.25m6.364.386-1.591 1.591M21 12h-2.25m-.386 6.364-1.591-1.591M12 18.75V21m-4.773-4.227-1.591 1.591M5.25 12H3m4.227-4.773L5.636 5.636M15.75 12a3.75 3.75 0 1 1-7.5 0 3.75 3.75 0 0 1 7.5 0Z"
                  />
                </svg>
              <% else %>
                <svg
                  xmlns="http://www.w3.org/2000/svg"
                  fill="none"
                  viewBox="0 0 24 24"
                  stroke-width="1.5"
                  stroke="currentColor"
                  class="size-6"
                >
                  <path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    d="M21.752 15.002A9.72 9.72 0 0 1 18 15.75c-5.385 0-9.75-4.365-9.75-9.75 0-1.33.266-2.597.748-3.752A9.753 9.753 0 0 0 3 11.25C3 16.635 7.365 21 12.75 21a9.753 9.753 0 0 0 9.002-5.998Z"
                  />
                </svg>
              <% end %>
            </button>
          </div>
        </header>

        <%!-- Main Content --%>
        <main class="flex-1 flex items-center justify-center px-3 py-4 sm:px-6 sm:py-5">
          <div class="w-full max-w-lg mx-auto">
            <%!-- Page Header --%>
            <div class="text-center mb-4 sm:mb-5">
              <div class="inline-flex items-center gap-1.5 rounded-full px-3 py-1 mb-2.5 bg-accent-soft">
                <span class="w-1.5 h-1.5 rounded-full bg-accent"></span>
                <span class="text-[10px] sm:text-[11px] font-semibold uppercase tracking-wider text-accent">
                  Landlord account activation
                </span>
              </div>

              <h1 class="font-serif-display text-2xl sm:text-3xl font-bold ink tracking-tight">
                Your property journey <span class="text-gold">starts here.</span>
              </h1>

              <p class="ink-dim text-xs sm:text-sm mt-1.5 max-w-md mx-auto leading-relaxed">
                Complete your account setup to access your landlord dashboard and list properties.
              </p>
            </div>

            <%!-- Form Card --%>
            <section class="pass-card rounded-2xl overflow-hidden">
              <div class="h-1 bg-accent"></div>

              <div class="p-5 sm:p-6">
                <%!-- Verification Notice --%>
                <div
                  :if={@verified?}
                  class="status-card rounded-xl px-3.5 py-2.5 flex items-center gap-3 mb-4"
                >
                  <div class="w-8 h-8 rounded-full bg-success-soft flex items-center justify-center shrink-0">
                    <.icon name="hero-shield-check" class="w-5 h-5 text-success" />
                  </div>

                  <div class="flex-1 min-w-0">
                    <p class="text-success text-xs sm:text-sm font-semibold leading-tight">
                      Verification completed
                    </p>
                    <p class="ink-dim text-xs mt-0.5">
                      Your landlord application has been approved.
                    </p>
                  </div>

                  <.icon name="hero-check-circle" class="w-4 h-4 text-success shrink-0" />
                </div>

                <%!-- Form Title --%>
                <div class="mb-4">
                  <h2 class="font-serif-display text-lg sm:text-xl font-semibold ink leading-tight">
                    Create your account
                  </h2>
                  <p class="ink-dim text-xs sm:text-sm mt-0.5">
                    Enter your details to activate your account.
                  </p>
                </div>

                <form
                  id="landlord-account-setup"
                  class="space-y-3.5"
                  phx-change="validate"
                  phx-submit="save_password"
                >
                  <%!-- Full name --%>
                  <div>
                    <label
                      for="full_name"
                      class="block text-xs sm:text-sm font-semibold ink-dim mb-1.5"
                    >
                      Full name
                    </label>

                    <div class="relative">
                      <.icon
                        name="hero-user"
                        class="absolute left-3.5 top-1/2 -translate-y-1/2 w-4 h-4 ink-faint pointer-events-none"
                      />

                      <input
                        id="full_name"
                        name="full_name"
                        type="text"
                        value={@landlord_name}
                        disabled
                        autocomplete="name"
                        placeholder="Verified landlord name"
                        class="pass-input w-full rounded-xl pl-10 pr-3.5 py-2.5 text-sm opacity-75 cursor-not-allowed"
                      />
                    </div>
                  </div>

                  <%!-- Email --%>
                  <div>
                    <label for="email" class="block text-xs sm:text-sm font-semibold ink-dim mb-1.5">
                      Email address
                    </label>

                    <div class="relative">
                      <.icon
                        name="hero-envelope"
                        class="absolute left-3.5 top-1/2 -translate-y-1/2 w-4 h-4 ink-faint pointer-events-none"
                      />

                      <input
                        id="email"
                        name="email"
                        type="email"
                        value={@landlord_email}
                        disabled
                        autocomplete="email"
                        placeholder="Verified email address"
                        class="pass-input w-full rounded-xl pl-10 pr-3.5 py-2.5 text-sm opacity-75 cursor-not-allowed"
                      />
                    </div>
                  </div>
                  <%!-- Password --%>
                  <div>
                    <label
                      for="password"
                      class="block text-xs sm:text-sm font-semibold ink-dim mb-1.5"
                    >
                      Create password
                    </label>

                    <div class="relative">
                      <input
                        id="password"
                        name="password"
                        type={if @show_password, do: "text", else: "password"}
                        autocomplete="new-password"
                        placeholder="Enter password"
                        required
                        value={@password}
                        minlength="8"
                        class="pass-input w-full rounded-xl pl-10 pr-10 py-2.5 text-sm"
                      />

                      <button
                        type="button"
                        phx-click="toggle_password"
                        class="absolute right-3 top-1/2 -translate-y-1/2 z-10 p-1 ink-faint hover:text-accent cursor-pointer"
                        title={if @show_password, do: "Hide password", else: "Show password"}
                        aria-label="Toggle password visibility"
                      >
                        <%= if @show_password do %>
                          <svg
                            xmlns="http://www.w3.org/2000/svg"
                            fill="none"
                            viewBox="0 0 24 24"
                            stroke-width="1.5"
                            stroke="currentColor"
                            class="size-6"
                          >
                            <path
                              stroke-linecap="round"
                              stroke-linejoin="round"
                              d="M3.98 8.223A10.477 10.477 0 0 0 1.934 12C3.226 16.338 7.244 19.5 12 19.5c.993 0 1.953-.138 2.863-.395M6.228 6.228A10.451 10.451 0 0 1 12 4.5c4.756 0 8.773 3.162 10.065 7.498a10.522 10.522 0 0 1-4.293 5.774M6.228 6.228 3 3m3.228 3.228 3.65 3.65m7.894 7.894L21 21m-3.228-3.228-3.65-3.65m0 0a3 3 0 1 0-4.243-4.243m4.242 4.242L9.88 9.88"
                            />
                          </svg>
                        <% else %>
                          <svg
                            xmlns="http://www.w3.org/2000/svg"
                            fill="none"
                            viewBox="0 0 24 24"
                            stroke-width="1.5"
                            stroke="currentColor"
                            class="size-6"
                          >
                            <path
                              stroke-linecap="round"
                              stroke-linejoin="round"
                              d="M2.036 12.322a1.012 1.012 0 0 1 0-.639C3.423 7.51 7.36 4.5 12 4.5c4.638 0 8.573 3.007 9.963 7.178.07.207.07.431 0 .639C20.577 16.49 16.64 19.5 12 19.5c-4.638 0-8.573-3.007-9.963-7.178Z"
                            />
                            <path
                              stroke-linecap="round"
                              stroke-linejoin="round"
                              d="M15 12a3 3 0 1 1-6 0 3 3 0 0 1 6 0Z"
                            />
                          </svg>
                        <% end %>
                      </button>
                    </div>
                  </div>

                  <%!-- Confirm Password --%>
                  <div>
                    <label
                      for="confirm_password"
                      class="block text-xs sm:text-sm font-semibold ink-dim mb-1.5"
                    >
                      Confirm password
                    </label>

                    <div class="relative">
                      <.icon
                        name="hero-shield-check"
                        class="absolute left-3.5 top-1/2 -translate-y-1/2 w-4 h-4 ink-faint pointer-events-none"
                      />

                      <input
                        id="confirm_password"
                        name="confirm_password"
                        type={if @show_confirmation, do: "text", else: "password"}
                        autocomplete="new-password"
                        placeholder="Enter your password again"
                        required
                        value={@confirm_password}
                        minlength="8"
                        class="pass-input w-full rounded-xl pl-10 pr-10 py-2.5 text-sm"
                      />

                      <button
                        type="button"
                        phx-click="toggle_confirmation"
                        class="absolute right-3 top-1/2 -translate-y-1/2 z-10 p-1 ink-faint hover:text-accent cursor-pointer"
                        title={if @show_confirmation, do: "Hide password", else: "Show password"}
                        aria-label="Toggle confirmation password visibility"
                      >
                        <%= if @show_confirmation do %>
                          <svg
                            xmlns="http://www.w3.org/2000/svg"
                            fill="none"
                            viewBox="0 0 24 24"
                            stroke-width="1.5"
                            stroke="currentColor"
                            class="size-6"
                          >
                            <path
                              stroke-linecap="round"
                              stroke-linejoin="round"
                              d="M3.98 8.223A10.477 10.477 0 0 0 1.934 12C3.226 16.338 7.244 19.5 12 19.5c.993 0 1.953-.138 2.863-.395M6.228 6.228A10.451 10.451 0 0 1 12 4.5c4.756 0 8.773 3.162 10.065 7.498a10.522 10.522 0 0 1-4.293 5.774M6.228 6.228 3 3m3.228 3.228 3.65 3.65m7.894 7.894L21 21m-3.228-3.228-3.65-3.65m0 0a3 3 0 1 0-4.243-4.243m4.242 4.242L9.88 9.88"
                            />
                          </svg>
                        <% else %>
                          <svg
                            xmlns="http://www.w3.org/2000/svg"
                            fill="none"
                            viewBox="0 0 24 24"
                            stroke-width="1.5"
                            stroke="currentColor"
                            class="size-6"
                          >
                            <path
                              stroke-linecap="round"
                              stroke-linejoin="round"
                              d="M2.036 12.322a1.012 1.012 0 0 1 0-.639C3.423 7.51 7.36 4.5 12 4.5c4.638 0 8.573 3.007 9.963 7.178.07.207.07.431 0 .639C20.577 16.49 16.64 19.5 12 19.5c-4.638 0-8.573-3.007-9.963-7.178Z"
                            />
                            <path
                              stroke-linecap="round"
                              stroke-linejoin="round"
                              d="M15 12a3 3 0 1 1-6 0 3 3 0 0 1 6 0Z"
                            />
                          </svg>
                        <% end %>
                      </button>
                    </div>
                  </div>

                  <%!-- Submit --%>
                  <button
                    type="submit"
                    class="btn-primary w-full rounded-xl py-3 mt-1.5 flex items-center justify-center gap-2 font-semibold text-sm cursor-pointer"
                  >
                    Finish setup
                    <svg
                      xmlns="http://www.w3.org/2000/svg"
                      fill="none"
                      viewBox="0 0 24 24"
                      stroke-width="1.5"
                      stroke="currentColor"
                      class="size-6"
                    >
                      <path
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        d="m5.25 4.5 7.5 7.5-7.5 7.5m6-15 7.5 7.5-7.5 7.5"
                      />
                    </svg>
                  </button>
                </form>

                <%!-- Security Notice --%>
                <div class="border-t border-token mt-4 pt-3 flex items-center justify-center gap-2">
                  <svg
                    xmlns="http://www.w3.org/2000/svg"
                    fill="none"
                    viewBox="0 0 24 24"
                    stroke-width="1.5"
                    stroke="currentColor"
                    class="size-6"
                  >
                    <path
                      stroke-linecap="round"
                      stroke-linejoin="round"
                      d="M9 12.75 11.25 15 15 9.75m-3-7.036A11.959 11.959 0 0 1 3.598 6 11.99 11.99 0 0 0 3 9.749c0 5.592 3.824 10.29 9 11.623 5.176-1.332 9-6.03 9-11.622 0-1.31-.21-2.571-.598-3.751h-.152c-3.196 0-6.1-1.248-8.25-3.285Z"
                    />
                  </svg>

                  <span class="text-xs ink-dim">
                    Your personal information is securely protected.
                  </span>
                </div>
              </div>
            </section>
          </div>
        </main>

        <%!-- Footer --%>
        <footer class="py-2.5 text-center text-xs ink-faint">
          © 2026 Home. All rights reserved.
        </footer>
      </div>
    </div>
    """
  end
end
