defmodule HomeWeb.Text.Settings do
  use HomeWeb, :live_view

  @impl true
  def mount(_params, _session, socket) do
    settings_user =
      case socket.assigns[:current_scope] do
        %{user: user} -> user
        _ -> nil
      end

    {:ok,
     socket
     |> assign(:active_modal, nil)
     |> assign(:settings_user, settings_user)}
  end

  @impl true
  def handle_event("toggle_theme", _params, socket) do
    theme = if socket.assigns.theme == "dark", do: "light", else: "dark"

    {:noreply,
     socket
     |> assign(:theme, theme)
     |> push_event("set-theme", %{theme: theme})}
  end

  def handle_event("restore_theme", %{"theme" => theme}, socket)
      when theme in ["dark", "light"] do
    {:noreply, assign(socket, :theme, theme)}
  end

  def handle_event("open_modal", %{"modal" => modal}, socket)
      when modal in ["help", "login"] do
    {:noreply, assign(socket, :active_modal, modal)}
  end

  def handle_event("close_modal", _params, socket) do
    {:noreply, assign(socket, :active_modal, nil)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} full_screen={true}>
      <main
        id="settings-page"
        phx-hook="HouseFinder"
        phx-window-keydown="close_modal"
        phx-key="Escape"
        class={[
          "house-finder relative isolate min-h-[100dvh] overflow-y-auto px-4 pb-[max(8rem,env(safe-area-inset-bottom))] pt-[max(1rem,env(safe-area-inset-top))] transition-colors sm:px-6 sm:py-12",
          if(@theme == "dark",
            do: "dark-theme text-slate-100",
            else: "text-slate-900"
          )
        ]}
      >
        <div class="pointer-events-none absolute inset-0 z-0 overflow-hidden">
          <div class="absolute -left-32 -top-32 h-80 w-80 rounded-full bg-blue-400/20 blur-3xl"></div>
          <div class="absolute -right-32 top-1/3 h-96 w-96 rounded-full bg-fuchsia-400/10 blur-3xl">
          </div>
          <div class="color-veil absolute inset-0"></div>
        </div>
        <div class="relative z-10 mx-auto max-w-3xl">
          <.link
            navigate="/"
            class={[
              "bottom-nav-glass mb-8 inline-flex items-center gap-2 rounded-full px-4 py-2 text-sm font-semibold transition hover:-translate-x-0.5",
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

          <header class="mb-8 sm:mb-10">
            <div class={[
              "mb-4 flex h-14 w-14 items-center justify-center rounded-2xl border shadow-lg shadow-blue-950/5 backdrop-blur-xl",
              if(@theme == "dark",
                do: "border-white/10 bg-white/5",
                else: "border-white/40 bg-white/50"
              )
            ]}>
              <.icon
                name="hero-adjustments-horizontal"
                class={[
                  "h-7 w-7",
                  if(@theme == "dark", do: "text-cyan-300", else: "text-blue-600")
                ]}
              />
            </div>
            <p class={[
              "text-xs font-bold uppercase tracking-[0.24em]",
              if(@theme == "dark", do: "text-cyan-300", else: "text-blue-700")
            ]}>
              Your account
            </p>
            <h1 class="mt-2 text-4xl font-bold tracking-tight sm:text-5xl">Settings</h1>
            <p class={[
              "mt-3 max-w-xl text-sm leading-relaxed sm:text-base",
              if(@theme == "dark", do: "text-slate-400", else: "text-slate-600")
            ]}>
              Manage your profile and preferences for HOME.
            </p>
          </header>

          <div class="space-y-4">
            <section class="glass-panel settings-card rounded-3xl p-5 sm:p-6">
              <div class="flex items-center justify-between gap-4">
                <div class="flex items-center gap-4">
                  <div class={[
                    "flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl",
                    if(@theme == "dark",
                      do: "bg-violet-400/10 text-violet-200",
                      else: "bg-indigo-50 text-indigo-700"
                    )
                  ]}>
                    <.icon
                      name={if(@theme == "dark", do: "hero-moon", else: "hero-sun")}
                      class="h-6 w-6"
                    />
                  </div>
                  <div>
                    <h2 class="font-semibold">Appearance</h2>
                    <p class={[
                      "mt-1 text-sm",
                      if(@theme == "dark", do: "text-slate-400", else: "text-slate-600")
                    ]}>
                      {if @theme == "dark", do: "Dark mode is on", else: "Light mode is on"}
                    </p>
                  </div>
                </div>
                <button
                  id="settings-theme-toggle"
                  type="button"
                  phx-click="toggle_theme"
                  aria-label={
                    if(@theme == "dark", do: "Switch to light mode", else: "Switch to dark mode")
                  }
                  role="switch"
                  aria-checked={@theme == "dark"}
                  class={[
                    "relative h-8 w-14 rounded-full transition-colors focus-visible:outline-none focus-visible:ring-4",
                    if(@theme == "dark",
                      do: "bg-cyan-500 focus-visible:ring-cyan-300/30",
                      else: "bg-blue-600 focus-visible:ring-blue-500/25"
                    )
                  ]}
                >
                  <span class={[
                    "absolute left-1 top-1 h-6 w-6 rounded-full bg-white shadow-md transition-transform",
                    if(@theme == "dark", do: "translate-x-6", else: "translate-x-0")
                  ]}>
                  </span>
                </button>
              </div>
            </section>

            <section class="glass-panel settings-card rounded-3xl p-5 sm:p-6">
              <div class="flex items-center gap-4">
                <div class={[
                  "flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl",
                  if(@theme == "dark",
                    do: "bg-rose-400/10 text-rose-200",
                    else: "bg-rose-50 text-rose-700"
                  )
                ]}>
                  <.icon name="hero-bell" class="h-6 w-6" />
                </div>
                <div class="min-w-0 flex-1">
                  <h2 class="font-semibold">Notifications</h2>
                  <p class={[
                    "mt-1 text-sm",
                    if(@theme == "dark", do: "text-slate-400", else: "text-slate-600")
                  ]}>
                    Notification controls are coming soon. Your current preferences are unchanged.
                  </p>
                </div>
                <span class={[
                  "rounded-full px-3 py-1 text-[10px] font-bold uppercase tracking-wider",
                  if(@theme == "dark",
                    do: "bg-slate-800 text-slate-400",
                    else: "bg-slate-100 text-slate-500"
                  )
                ]}>
                  Soon
                </span>
              </div>
            </section>
          </div>
        </div>

        <nav
          id="settings-bottom-nav"
          aria-label="Settings actions"
          class="bottom-nav-glass fixed bottom-[max(1rem,env(safe-area-inset-bottom))] left-1/2 z-40 flex w-[min(94vw,28rem)] -translate-x-1/2 items-stretch justify-around gap-1 rounded-3xl p-2 shadow-2xl"
        >
          <button
            id="settings-nav-current"
            type="button"
            class="bottom-nav-item active flex min-w-0 flex-1 flex-col items-center gap-1 rounded-2xl px-3 py-2 text-xs font-semibold"
            aria-current="page"
          >
            <svg
              aria-hidden="true"
              class="h-5 w-5"
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              stroke-width="1.8"
            >
              <path
                stroke-linecap="round"
                stroke-linejoin="round"
                d="M10.3 3.2a1.8 1.8 0 0 1 3.4 0l.3 1a7.9 7.9 0 0 1 1.5.9l1-.3a1.8 1.8 0 0 1 2.4 2l-.4 1a7.9 7.9 0 0 1 .6 1.7l.9.6a1.8 1.8 0 0 1 0 3l-.9.6a7.9 7.9 0 0 1-.6 1.7l.4 1a1.8 1.8 0 0 1-2.4 2l-1-.3a7.9 7.9 0 0 1-1.5.9l-.3 1a1.8 1.8 0 0 1-3.4 0l-.3-1a7.9 7.9 0 0 1-1.5-.9l-1 .3a1.8 1.8 0 0 1-2.4-2l.4-1a7.9 7.9 0 0 1-.6-1.7l-.9-.6a1.8 1.8 0 0 1 0-3l.9-.6a7.9 7.9 0 0 1 .6-1.7l-.4-1a1.8 1.8 0 0 1 2.4-2l1 .3a7.9 7.9 0 0 1 1.5-.9l.3-1Z"
              />
              <circle cx="12" cy="12" r="3" />
            </svg>
            <span>Settings</span>
          </button>
          <button
            id="settings-nav-help"
            type="button"
            phx-click="open_modal"
            phx-value-modal="help"
            class="bottom-nav-item flex min-w-0 flex-1 flex-col items-center gap-1 rounded-2xl px-3 py-2 text-xs font-semibold"
          >
            <svg
              aria-hidden="true"
              class="h-5 w-5"
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              stroke-width="1.8"
            >
              <circle cx="12" cy="12" r="9" />
              <path
                stroke-linecap="round"
                stroke-linejoin="round"
                d="M9.6 9a2.5 2.5 0 1 1 4.2 1.8c-1.1 1-1.8 1.3-1.8 2.7M12 17h.01"
              />
            </svg>
            <span>Help</span>
          </button>
          <button
            id="settings-nav-account"
            type="button"
            phx-click="open_modal"
            phx-value-modal="login"
            class="bottom-nav-item flex min-w-0 flex-1 flex-col items-center gap-1 rounded-2xl px-3 py-2 text-xs font-semibold"
          >
            <svg
              aria-hidden="true"
              class="h-5 w-5"
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              stroke-width="1.8"
            >
              <path
                stroke-linecap="round"
                stroke-linejoin="round"
                d="M15 8V5.8A1.8 1.8 0 0 0 13.2 4H6.8A1.8 1.8 0 0 0 5 5.8v12.4A1.8 1.8 0 0 0 6.8 20h6.4a1.8 1.8 0 0 0 1.8-1.8V16M10 12h9m0 0-3.5-3.5M19 12l-3.5 3.5"
              />
            </svg>
            <span>{if @settings_user, do: "Account", else: "Sign in"}</span>
          </button>
        </nav>

        <%= if @active_modal do %>
          <div class="fixed inset-0 z-[100] flex items-center justify-center p-3 sm:p-5">
            <button
              type="button"
              aria-label="Close dialog"
              phx-click="close_modal"
              class="absolute inset-0 cursor-default bg-slate-950/65 backdrop-blur-sm"
            >
            </button>
            <section
              id="settings-action-modal"
              role="dialog"
              aria-modal="true"
              aria-labelledby="settings-action-title"
              class="glass-panel settings-modal relative z-10 max-h-[calc(100dvh-1.5rem)] w-full max-w-lg overflow-y-auto overscroll-contain rounded-3xl p-5 shadow-2xl sm:max-h-[calc(100dvh-2.5rem)] sm:p-7"
            >
              <div class="mb-5 flex items-start justify-between gap-4">
                <div>
                  <p class={[
                    "text-xs font-bold uppercase tracking-[0.2em]",
                    if(@theme == "dark", do: "text-cyan-300", else: "text-blue-600")
                  ]}>
                    HOME · ACCOUNT
                  </p>
                  <h2 id="settings-action-title" class="mt-1 text-2xl font-bold">
                    <%= cond do %>
                      <% @active_modal == "help" -> %>
                        How can we help?
                      <% @settings_user -> %>
                        Your HOME account
                      <% true -> %>
                        Sign in to HOME
                    <% end %>
                  </h2>
                </div>
                <button
                  type="button"
                  phx-click="close_modal"
                  aria-label="Close"
                  class="bottom-nav-glass flex h-10 w-10 shrink-0 items-center justify-center rounded-full"
                >
                  <svg
                    aria-hidden="true"
                    class="h-5 w-5"
                    viewBox="0 0 24 24"
                    fill="none"
                    stroke="currentColor"
                    stroke-width="2"
                  >
                    <path stroke-linecap="round" stroke-linejoin="round" d="m6 6 12 12M18 6 6 18" />
                  </svg>
                </button>
              </div>
              <%= if @active_modal == "help" do %>
                <p class={[
                  "text-sm leading-6",
                  if(@theme == "dark", do: "text-slate-300", else: "text-slate-600")
                ]}>
                  A quick guide to getting started with HOME.
                </p>
                <div class="mt-5 space-y-3">
                  <div class={[
                    "flex items-start gap-3 rounded-2xl border p-4",
                    if(@theme == "dark",
                      do: "border-white/10 bg-white/5",
                      else: "border-slate-200/80 bg-white/45"
                    )
                  ]}>
                    <span class={[
                      "flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-blue-500/10",
                      if(@theme == "dark", do: "text-cyan-300", else: "text-blue-700")
                    ]}>
                      <svg
                        aria-hidden="true"
                        class="h-5 w-5"
                        viewBox="0 0 24 24"
                        fill="none"
                        stroke="currentColor"
                        stroke-width="1.8"
                      >
                        <circle cx="10.8" cy="10.8" r="6.8" />
                        <path stroke-linecap="round" d="m16 16 4.5 4.5" />
                      </svg>
                    </span>
                    <div>
                      <h3 class="text-sm font-semibold">Find a place</h3>
                      <p class={[
                        "mt-1 text-xs leading-relaxed",
                        if(@theme == "dark", do: "text-slate-400", else: "text-slate-600")
                      ]}>
                        Browse homes, open a listing, and explore its available units and photos.
                      </p>
                    </div>
                  </div>
                  <div class={[
                    "flex items-start gap-3 rounded-2xl border p-4",
                    if(@theme == "dark",
                      do: "border-white/10 bg-white/5",
                      else: "border-slate-200/80 bg-white/45"
                    )
                  ]}>
                    <span class={[
                      "flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-violet-500/10",
                      if(@theme == "dark", do: "text-violet-300", else: "text-violet-700")
                    ]}>
                      <svg
                        aria-hidden="true"
                        class="h-5 w-5"
                        viewBox="0 0 24 24"
                        fill="none"
                        stroke="currentColor"
                        stroke-width="1.8"
                      >
                        <rect x="3.5" y="5" width="17" height="16" rx="2" />
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          d="M7.5 3v4M16.5 3v4M3.5 9.5h17M8 13h.01M12 13h.01M16 13h.01M8 17h.01M12 17h.01"
                        />
                      </svg>
                    </span>
                    <div>
                      <h3 class="text-sm font-semibold">Request a booking</h3>
                      <p class={[
                        "mt-1 text-xs leading-relaxed",
                        if(@theme == "dark", do: "text-slate-400", else: "text-slate-600")
                      ]}>
                        Choose an available unit and send a booking request to the owner.
                      </p>
                    </div>
                  </div>
                </div>
                <div class={[
                  "mt-6 border-t pt-5",
                  if(@theme == "dark", do: "border-white/10", else: "border-slate-200/70")
                ]}>
                  <h3 class="text-sm font-semibold">Contact us</h3>
                  <p class={[
                    "mt-1 text-xs",
                    if(@theme == "dark", do: "text-slate-400", else: "text-slate-600")
                  ]}>
                    We’re happy to help with your questions.
                  </p>
                  <div class="mt-4 grid gap-3 sm:grid-cols-2">
                    <a
                      id="settings-support-email"
                      href="mailto:masterhenry123@gmail.com"
                      class="settings-contact flex min-w-0 items-center gap-3 rounded-2xl border p-3 transition hover:-translate-y-0.5"
                    >
                      <span class={[
                        "flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-blue-500/10",
                        if(@theme == "dark", do: "text-cyan-300", else: "text-blue-700")
                      ]}>
                        <svg
                          aria-hidden="true"
                          class="h-5 w-5"
                          viewBox="0 0 24 24"
                          fill="none"
                          stroke="currentColor"
                          stroke-width="1.8"
                        >
                          <rect x="3" y="5" width="18" height="14" rx="2" />
                          <path stroke-linecap="round" stroke-linejoin="round" d="m4 7 8 6 8-6" />
                        </svg>
                      </span>
                      <span class="min-w-0">
                        <span class="block text-xs font-semibold">Email</span>
                        <span class="block truncate text-[11px] opacity-75">
                          masterhenry123@gmail.com
                        </span>
                      </span>
                    </a>
                    <a
                      id="settings-support-whatsapp"
                      href="https://wa.me/254759027692"
                      target="_blank"
                      rel="noopener noreferrer"
                      class="settings-contact flex min-w-0 items-center gap-3 rounded-2xl border p-3 transition hover:-translate-y-0.5"
                    >
                      <span class={[
                        "flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-emerald-500/10",
                        if(@theme == "dark", do: "text-emerald-300", else: "text-emerald-700")
                      ]}>
                        <svg
                          aria-hidden="true"
                          class="h-5 w-5"
                          viewBox="0 0 24 24"
                          fill="currentColor"
                        >
                          <path d="M12.04 2a9.8 9.8 0 0 0-8.37 14.9L2.4 22l5.22-1.23A9.8 9.8 0 1 0 12.04 2Zm0 17.82a8 8 0 0 1-4.08-1.12l-.29-.17-3.1.73.76-3.02-.19-.31a8 8 0 1 1 6.9 3.89Zm4.39-5.99c-.24-.12-1.42-.7-1.64-.78-.22-.08-.38-.12-.54.12-.16.24-.62.78-.76.94-.14.16-.28.18-.52.06-.24-.12-1.01-.37-1.92-1.18-.71-.63-1.19-1.42-1.33-1.66-.14-.24-.02-.37.1-.49.11-.11.24-.28.36-.42.12-.14.16-.24.24-.4.08-.16.04-.3-.02-.42-.06-.12-.54-1.3-.74-1.78-.19-.46-.39-.4-.54-.41h-.46c-.16 0-.42.06-.64.3-.22.24-.84.82-.84 2s.86 2.31.98 2.47c.12.16 1.69 2.58 4.1 3.62.57.25 1.02.4 1.37.51.58.18 1.1.16 1.51.1.46-.07 1.42-.58 1.62-1.14.2-.56.2-1.04.14-1.14-.06-.1-.22-.16-.46-.28Z" />
                        </svg>
                      </span>
                      <span class="min-w-0">
                        <span class="block text-xs font-semibold">WhatsApp</span>
                        <span class="block truncate text-[11px] opacity-75">0759027692</span>
                      </span>
                    </a>
                  </div>
                </div>
                <.link
                  navigate="/"
                  class="mt-5 flex w-full items-center justify-center gap-2 rounded-2xl bg-blue-600 px-5 py-3 text-sm font-bold text-white transition hover:bg-blue-700"
                >
                  Browse homes
                  <svg
                    aria-hidden="true"
                    class="h-4 w-4"
                    viewBox="0 0 24 24"
                    fill="none"
                    stroke="currentColor"
                    stroke-width="2"
                  >
                    <path stroke-linecap="round" stroke-linejoin="round" d="M5 12h14m-6-6 6 6-6 6" />
                  </svg>
                </.link>
              <% else %>
                <p class={[
                  "text-sm leading-6",
                  if(@theme == "dark", do: "text-slate-300", else: "text-slate-600")
                ]}>
                  {if @settings_user,
                    do:
                      "You're signed in. Choose an option below to continue or use another account.",
                    else: "Sign in or create an account to save homes and manage your bookings."}
                </p>
                <div class="mt-4 grid gap-3">
                  <.link
                    id="settings-email-login"
                    navigate="/users/log-in"
                    class="settings-action flex min-h-12 items-center justify-between rounded-2xl border px-4 py-3 text-sm font-semibold transition hover:bg-blue-500/10"
                  >
                    <span class="flex items-center gap-3">
                      <svg
                        aria-hidden="true"
                        class="h-5 w-5"
                        viewBox="0 0 24 24"
                        fill="none"
                        stroke="currentColor"
                        stroke-width="1.8"
                      >
                        <rect x="3" y="5" width="18" height="14" rx="2" />
                        <path stroke-linecap="round" stroke-linejoin="round" d="m4 7 8 6 8-6" />
                      </svg>
                      <span>
                        <span class="block">Log in with email</span>
                        <span class="mt-0.5 block text-xs font-normal opacity-70">
                          Use your email and password
                        </span>
                      </span>
                    </span>
                    <svg
                      aria-hidden="true"
                      class="h-5 w-5"
                      viewBox="0 0 24 24"
                      fill="none"
                      stroke="currentColor"
                      stroke-width="1.8"
                    >
                      <path stroke-linecap="round" stroke-linejoin="round" d="M5 12h14m-6-6 6 6-6 6" />
                    </svg>
                  </.link>
                  <a
                    id="settings-signup-google"
                    href="/auth/google"
                    class="flex min-h-12 items-center justify-center gap-3 rounded-2xl bg-white px-4 py-3 text-sm font-semibold text-slate-900 shadow-sm transition hover:bg-slate-100 focus-visible:outline-none focus-visible:ring-4 focus-visible:ring-blue-500/30"
                  >
                    <svg aria-hidden="true" class="h-5 w-5" viewBox="0 0 24 24">
                      <path
                        fill="#4285F4"
                        d="M21.35 12.27c0-.79-.07-1.55-.2-2.27H12v4.3h5.23a4.47 4.47 0 0 1-1.94 2.93v2.78h3.14c1.84-1.69 2.92-4.18 2.92-7.01Z"
                      />
                      <path
                        fill="#34A853"
                        d="M12 21.75c2.62 0 4.82-.87 6.43-2.36l-3.14-2.78c-.87.58-1.99.92-3.29.92-2.53 0-4.67-1.71-5.44-4.01H3.32v2.87A9.72 9.72 0 0 0 12 21.75Z"
                      />
                      <path
                        fill="#FBBC05"
                        d="M6.56 13.52A5.84 5.84 0 0 1 6.26 12c0-.53.1-1.03.3-1.52V7.61H3.32A9.75 9.75 0 0 0 2.25 12c0 1.57.38 3.06 1.07 4.39l3.24-2.87Z"
                      />
                      <path
                        fill="#EA4335"
                        d="M12 6.47c1.43 0 2.71.49 3.72 1.45l2.79-2.79C16.81 3.54 14.61 2.25 12 2.25a9.72 9.72 0 0 0-8.68 5.36l3.24 2.87c.77-2.3 2.91-4.01 5.44-4.01Z"
                      />
                    </svg>
                    Continue with Google
                  </a>
                  <button
                    id="settings-signup-apple"
                    type="button"
                    disabled
                    aria-describedby="apple-signup-status"
                    class="flex min-h-12 cursor-not-allowed items-center justify-center gap-3 rounded-2xl bg-black px-4 py-3 text-sm font-semibold text-white opacity-70"
                  >
                    <svg aria-hidden="true" class="h-5 w-5" viewBox="0 0 24 24" fill="currentColor">
                      <path d="M16.67 12.27c0-2.15 1.76-3.19 1.84-3.24a3.96 3.96 0 0 0-3.11-1.68c-1.31-.14-2.58.79-3.25.79-.68 0-1.7-.77-2.81-.75a4.13 4.13 0 0 0-3.47 2.12c-1.5 2.6-.38 6.42 1.06 8.53.72 1.03 1.55 2.18 2.64 2.14 1.06-.04 1.46-.68 2.74-.68 1.27 0 1.63.68 2.75.65 1.15-.02 1.87-1.03 2.56-2.07.83-1.18 1.16-2.34 1.18-2.4-.03-.01-2.13-.81-2.13-3.41ZM14.54 6.06c.58-.73.98-1.72.87-2.73-.84.04-1.89.58-2.49 1.29-.54.64-1.02 1.67-.89 2.63.95.07 1.92-.48 2.51-1.19Z" />
                    </svg>
                    Continue with Apple
                  </button>
                  <p id="apple-signup-status" class="text-center text-xs text-slate-500">
                    Apple sign-in is not available yet.
                  </p>
                  <.link
                    navigate="/users/register"
                    class="settings-action flex min-h-12 items-center justify-center gap-2 rounded-2xl border px-4 py-3 text-sm font-semibold transition hover:bg-blue-500/10"
                  >
                    <svg
                      aria-hidden="true"
                      class="h-5 w-5"
                      viewBox="0 0 24 24"
                      fill="none"
                      stroke="currentColor"
                      stroke-width="1.8"
                    >
                      <rect x="3" y="5" width="18" height="14" rx="2" />
                      <path stroke-linecap="round" stroke-linejoin="round" d="m4 7 8 6 8-6" />
                    </svg>
                    Sign up with email
                  </.link>
                </div>
                <p class={[
                  "mt-5 text-center text-sm",
                  if(@theme == "dark", do: "text-slate-400", else: "text-slate-600")
                ]}>
                  Already have an account?
                  <.link
                    navigate="/users/log-in"
                    class={[
                      "ml-1 font-bold underline-offset-4 hover:underline",
                      if(@theme == "dark", do: "text-cyan-300", else: "text-blue-700")
                    ]}
                  >
                    Log in
                  </.link>
                </p>
                <%= if @settings_user do %>
                  <.link
                    navigate="/users/settings"
                    class="settings-action mt-4 flex min-h-11 w-full items-center justify-between rounded-2xl border px-4 py-3 text-sm font-semibold transition hover:bg-blue-500/10"
                  >
                    Manage account
                    <svg
                      aria-hidden="true"
                      class="h-5 w-5"
                      viewBox="0 0 24 24"
                      fill="none"
                      stroke="currentColor"
                      stroke-width="1.8"
                    >
                      <path stroke-linecap="round" stroke-linejoin="round" d="M7 17 17 7M7 7h10v10" />
                    </svg>
                  </.link>
                <% end %>
              <% end %>
            </section>
          </div>
        <% end %>
        <style>
          .house-finder {
            --color-bg: #f3f6fb;
            --color-grid: rgba(35,75,150,0.055);
            --color-text: #111827;
            --color-text-dim: #56647a;
            --accent-1: #0055ff;
            --accent-2: #ff0099;
            --glass-bg: rgba(255,255,255,0.68);
            --glass-border: rgba(255,255,255,0.82);
            background:
              radial-gradient(ellipse at 50% 0%, rgba(37,99,235,0.07), transparent 55%),
              var(--color-bg);
          }
          .house-finder.dark-theme {
            --color-bg: #080b14;
            --color-grid: rgba(0,240,255,0.03);
            --color-text: #e8e8f0;
            --color-text-dim: #9aa8bd;
            --accent-1: #00d9f5;
            --accent-2: #bc13fe;
            --glass-bg: rgba(15,20,34,0.72);
            --glass-border: rgba(255,255,255,0.1);
            background:
              radial-gradient(ellipse at 50% 0%, rgba(0,217,245,0.09), transparent 50%),
              var(--color-bg);
          }
          .settings-card {
            border-color: color-mix(in srgb, var(--glass-border) 84%, var(--accent-1));
            box-shadow: 0 16px 40px rgba(20,40,80,0.08), inset 0 1px rgba(255,255,255,0.65);
            transition: transform 180ms ease, border-color 180ms ease, box-shadow 180ms ease;
          }
          .settings-card:hover {
            transform: translateY(-2px);
            border-color: color-mix(in srgb, var(--accent-1) 28%, var(--glass-border));
            box-shadow: 0 20px 46px rgba(20,40,80,0.12), inset 0 1px rgba(255,255,255,0.65);
          }
          .dark-theme .settings-card {
            box-shadow: 0 18px 42px rgba(0,0,0,0.22), inset 0 1px rgba(255,255,255,0.04);
          }
          .dark-theme .settings-card:hover {
            box-shadow: 0 22px 50px rgba(0,0,0,0.3), inset 0 1px rgba(255,255,255,0.06);
          }
          .bottom-nav-glass {
            background: color-mix(in srgb, var(--glass-bg) 92%, transparent);
            border: 1px solid var(--glass-border);
            backdrop-filter: blur(24px) saturate(170%);
            -webkit-backdrop-filter: blur(24px) saturate(170%);
          }
          .bottom-nav-item {
            color: var(--color-text-dim);
            transition: color 160ms ease, background 160ms ease, transform 160ms ease;
          }
          .bottom-nav-item:hover {
            color: var(--color-text);
            background: color-mix(in srgb, var(--color-text) 6%, transparent);
          }
          .bottom-nav-item:active { transform: scale(0.96); }
          .bottom-nav-item.active {
            color: var(--accent-1);
            background: color-mix(in srgb, var(--accent-1) 10%, transparent);
          }
          .settings-action {
            color: var(--color-text);
            border-color: color-mix(in srgb, var(--glass-border) 75%, var(--accent-1));
            background: color-mix(in srgb, var(--glass-bg) 84%, transparent);
          }
          .settings-contact {
            color: var(--color-text);
            border-color: color-mix(in srgb, var(--glass-border) 75%, var(--accent-1));
            background: color-mix(in srgb, var(--glass-bg) 84%, transparent);
          }
          .settings-modal { background: var(--glass-bg); color: var(--color-text); }
          .color-veil {
            background: linear-gradient(135deg, color-mix(in srgb, var(--accent-1) 7%, transparent), transparent 52%, color-mix(in srgb, var(--accent-2) 6%, transparent));
            mix-blend-mode: soft-light;
          }
          @media (prefers-reduced-motion: reduce) {
            .settings-card, .bottom-nav-item { transition: none; }
            .settings-card:hover, .bottom-nav-item:active { transform: none; }
          }
        </style>
      </main>
    </Layouts.app>
    """
  end
end
