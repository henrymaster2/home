defmodule HomeWeb.Process.Text do
  use HomeWeb, :live_view
  alias Home.Accounts

  @verification_chat_sections [
    "Personal Details",
    "Identity Verification",
    "Property Details",
    "Billing & Payment"
  ]

  @process_token_salt "landlord-process"
  @password_setup_salt "landlord-password-setup"
  @impl true
  def mount(params, _session, socket) do
    landlord = current_landlord(params, socket)

    if connected?(socket) and landlord do
      Accounts.subscribe_landlord_verification(landlord.id)
    end

    steps = build_verification_steps(landlord)
    completed_steps_count = Enum.count(steps, & &1.completed?)
    total_steps_count = length(steps)

    progress_percentage =
      if total_steps_count > 0,
        do: round(completed_steps_count / total_steps_count * 100),
        else: 0

    chat_messages = chat_messages_for_landlord(landlord)
    chat_sections = chat_sections(chat_messages)

    {:ok,
     socket
     |> assign(:page_title, "Home - Verification Status")
     |> assign(:landlord, landlord)
     |> assign(:greeting, greeting())
     |> assign(:first_name, first_name(landlord))
     |> assign(:steps, steps)
     |> assign(:active_tab, "1")
     |> assign(:completed_steps_count, completed_steps_count)
     |> assign(:total_steps_count, total_steps_count)
     |> assign(:progress_percentage, progress_percentage)
     |> assign(:show_chat, false)
     |> assign(:show_verified_modal, landlord && landlord.verification_status == "approved")
     |> assign(:chat_messages, chat_messages)
     |> assign(:chat_sections, chat_sections)
     |> assign(:active_chat_section, List.last(chat_sections))
     |> assign(:unread_messages, unread_message_counts(chat_messages))
     |> assign(
       :latest_unread_section,
       latest_unread_section(unread_message_counts(chat_messages), chat_sections)
     )
     |> assign(:message_text, "")}
  end

  @impl true
  def handle_info({:landlord_message_updated, landlord}, socket) do
    updated_landlord = Accounts.get_landlord_with_documents(landlord.id) || landlord
    chat_messages = chat_messages_for_landlord(updated_landlord)

    {:noreply,
     socket
     |> assign(:landlord, updated_landlord)
     |> assign(:chat_messages, chat_messages)
     |> assign(:chat_sections, chat_sections(chat_messages))
     |> assign(:unread_messages, unread_message_counts(chat_messages))
     |> assign(
       :latest_unread_section,
       latest_unread_section(unread_message_counts(chat_messages), chat_sections(chat_messages))
     )}
  end

  @impl true
  def handle_info(
        {:verification_status_updated,
         %{landlord: updated_landlord, section: section, status: status}},
        socket
      ) do
    section_title = human_section(section)

    updated_landlord =
      if socket.assigns.show_chat and socket.assigns.active_chat_section == section_title do
        case Accounts.mark_section_messages_read(updated_landlord, section_title, "landlord") do
          {:ok, landlord} -> landlord
          {:error, _changeset} -> updated_landlord
        end
      else
        updated_landlord
      end

    chat_messages = chat_messages_for_landlord(updated_landlord)
    chat_sections = chat_sections(chat_messages)
    unread_messages = unread_message_counts(chat_messages)
    latest_unread_section = latest_unread_section(unread_messages, chat_sections)

    steps = build_verification_steps(updated_landlord)
    completed_steps_count = Enum.count(steps, & &1.completed?)
    total_steps_count = length(steps)

    progress_percentage =
      if total_steps_count > 0,
        do: round(completed_steps_count / total_steps_count * 100),
        else: 0

    flash_type = if status in ["rejected", "inquired"], do: :error, else: :info

    flash_msg =
      case status do
        "approved" ->
          if section == "Final Approval",
            do: "Your account has been verified successfully.",
            else: "#{section} has been approved!"

        "rejected" ->
          "Action required: #{section} needs revisions."

        "inquired" ->
          "Admin sent an inquiry regarding your #{section}."

        _ ->
          "Verification status updated."
      end

    {:noreply,
     socket
     |> assign(:landlord, updated_landlord)
     |> assign(:steps, steps)
     |> assign(:chat_messages, chat_messages)
     |> assign(:chat_sections, chat_sections)
     |> assign(
       :active_chat_section,
       socket.assigns.active_chat_section || List.last(chat_sections)
     )
     |> assign(:unread_messages, unread_messages)
     |> assign(:latest_unread_section, latest_unread_section)
     |> assign(:completed_steps_count, completed_steps_count)
     |> assign(:progress_percentage, progress_percentage)
     |> assign(:show_verified_modal, updated_landlord.verification_status == "approved")
     |> put_flash(flash_type, flash_msg)}
  end

  @impl true
  def handle_event("select_tab", %{"tab" => tab}, socket) do
    {:noreply, assign(socket, :active_tab, tab)}
  end

  def handle_event("select_chat_section", %{"section" => section}, socket) do
    if section in socket.assigns.chat_sections do
      {:noreply, mark_chat_section_read(socket, section)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("toggle_theme", _, socket) do
    new_theme =
      if socket.assigns.theme == "dark" do
        "light"
      else
        "dark"
      end

    {:noreply,
     socket
     |> assign(:theme, new_theme)
     |> push_event("set-theme", %{theme: new_theme})}
  end

  @impl true
  def handle_event("restore_theme", %{"theme" => theme}, socket)
      when theme in ["dark", "light"] do
    {:noreply, assign(socket, :theme, theme)}
  end

  def handle_event("toggle_chat", _params, socket) do
    if socket.assigns.show_chat do
      {:noreply, assign(socket, :show_chat, false)}
    else
      section =
        socket.assigns.latest_unread_section ||
          latest_unread_section(socket.assigns.unread_messages, socket.assigns.chat_sections) ||
          socket.assigns.active_chat_section ||
          List.last(socket.assigns.chat_sections)

      {:noreply,
       socket
       |> assign(:show_chat, true)
       |> mark_chat_section_read(section)}
    end
  end

  @impl true
  def handle_event("continue_to_house", _params, socket) do
    case socket.assigns.landlord do
      %{id: id, verification_status: "approved"} ->
        token = Phoenix.Token.sign(HomeWeb.Endpoint, @password_setup_salt, id)
        {:noreply, push_navigate(socket, to: ~p"/pass?token=#{token}")}

      _ ->
        {:noreply,
         socket
         |> put_flash(:error, "Your landlord account must be approved before setting a password.")
         |> push_navigate(to: ~p"/pass")}
    end
  end

  def handle_event("update_message", %{"message" => msg}, socket) do
    {:noreply, assign(socket, :message_text, msg)}
  end

  def handle_event("send_message", %{"message" => msg}, socket) when byte_size(msg) > 0 do
    case socket.assigns.landlord do
      nil ->
        {:noreply,
         put_flash(socket, :error, "Could not send message: landlord profile not found.")}

      landlord ->
        section =
          socket.assigns.active_chat_section || latest_admin_section(socket.assigns.chat_messages)

        case Accounts.add_section_inquiry_message(landlord, section, "landlord", msg) do
          {:ok, updated_landlord} ->
            chat_messages = chat_messages_for_landlord(updated_landlord)

            {:noreply,
             socket
             |> assign(:landlord, updated_landlord)
             |> assign(:chat_messages, chat_messages)
             |> assign(:chat_sections, chat_sections(chat_messages))
             |> assign(:active_chat_section, section)
             |> assign(:message_text, "")}

          {:error, _changeset} ->
            {:noreply, put_flash(socket, :error, "Could not send message. Please try again.")}
        end
    end
  end

  def handle_event("send_message", _params, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <section
        id="landlord-verification-process"
        phx-hook="HouseFinder"
        class={[
          "fixed inset-0 z-40 overflow-y-auto transition-colors duration-200",
          @theme == "dark" && "bg-[#0b1220] text-slate-100",
          @theme == "light" && "bg-[#f8fafc] text-slate-900"
        ]}
      >
        <div class="min-h-[100dvh]">
          <div class="mx-auto flex min-h-[100dvh] w-full max-w-5xl flex-col px-4 py-6 sm:px-6 lg:px-8">
            <%!-- Top Centered Branding & Header Content --%>
            <header class={[
              "relative flex flex-col items-center justify-center border-b pb-6 text-center",
              @theme == "dark" && "border-slate-800",
              @theme == "light" && "border-slate-200"
            ]}>
              <%!-- Theme Switcher & Progress Percentage (Top Right) --%>
              <div class="mb-4 flex items-center justify-end gap-3 sm:absolute sm:right-0 sm:top-0 sm:mb-0">
                <button
                  type="button"
                  phx-click="toggle_theme"
                  class={[
                    "flex size-10 items-center justify-center rounded-full border transition active:scale-95",
                    @theme == "dark" &&
                      "border-slate-700 bg-[#0e1626] text-amber-400 hover:bg-slate-800",
                    @theme == "light" &&
                      "border-slate-300 bg-white text-slate-700 shadow-sm hover:bg-slate-100"
                  ]}
                  title={"Switch to #{if @theme == "dark", do: "Light", else: "Dark"} mode"}
                >
                  <%= if @theme == "dark" do %>
                    <!-- Sun icon - shown in dark mode -->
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
                    <!-- Moon icon - shown in light mode -->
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
                        d="M21.752 15.002A9.72 9.72 0 0 1 18 15.75c-5.385 0-9.75-4.365-9.75-9.75c0-1.33.266-2.597.748-3.752A9.753 9.753 0 0 0 3 11.25C3 16.635 7.365 21 12.75 21a9.753 9.753 0 0 0 9.002-5.998Z"
                      />
                    </svg>
                  <% end %>
                </button>

                <div class="text-right">
                  <p class={[
                    "text-[10px] font-semibold uppercase tracking-wider",
                    @theme == "dark" && "text-slate-400",
                    @theme == "light" && "text-slate-500"
                  ]}>
                    Progress
                  </p>
                  <p class="text-lg font-bold text-emerald-500">{@progress_percentage}%</p>
                </div>
              </div>

              <h1 class={[
                "text-3xl font-extrabold tracking-tight sm:text-4xl md:text-5xl",
                @theme == "dark" && "text-white",
                @theme == "light" && "text-slate-900"
              ]}>
                Home
              </h1>

              <%!-- Dynamic Greeting & Subtitle --%>
              <div class="mt-2 space-y-1">
                <h2 class={[
                  "text-lg font-bold sm:text-xl md:text-2xl",
                  @theme == "dark" && "text-slate-100",
                  @theme == "light" && "text-slate-800"
                ]}>
                  {@greeting}{if @first_name, do: " #{@first_name}", else: ""}
                </h2>
                <p class={[
                  "text-xs sm:text-sm",
                  @theme == "dark" && "text-slate-400",
                  @theme == "light" && "text-slate-600"
                ]}>
                  Your documents have been submitted for verification steps.<br />
                  ⚠️these are official documents avoid sharing this link with anyone
                </p>
              </div>

              <%!-- Progress Badge Banner --%>
              <div class={[
                "mt-6 flex w-full max-w-md items-center justify-between gap-4 rounded-2xl border p-4 shadow-sm",
                @theme == "dark" && "border-slate-800 bg-[#0e1626]",
                @theme == "light" && "border-slate-200 bg-white"
              ]}>
                <div class="flex size-12 shrink-0 items-center justify-center rounded-xl bg-emerald-500/20 text-emerald-500">
                  <.icon name="hero-shield-check" class="size-7" />
                </div>
                <div class="flex-1 text-left">
                  <div class="flex items-center justify-between gap-3">
                    <p class="text-xs font-semibold uppercase tracking-wider text-emerald-500">
                      Overall Progress
                    </p>
                    <span class="text-sm font-bold text-emerald-500">{@progress_percentage}%</span>
                  </div>
                  <p class={[
                    "mt-0.5 text-xs font-medium sm:text-sm",
                    @theme == "dark" && "text-slate-300",
                    @theme == "light" && "text-slate-700"
                  ]}>
                    {@completed_steps_count} of {@total_steps_count} Steps Ready
                  </p>
                  <div class={[
                    "mt-2 h-2 w-full overflow-hidden rounded-full",
                    @theme == "dark" && "bg-slate-800",
                    @theme == "light" && "bg-slate-100"
                  ]}>
                    <div
                      class="h-full rounded-full bg-blue-600 transition-all duration-500"
                      style={"width: #{@progress_percentage}%"}
                    >
                    </div>
                  </div>
                </div>
              </div>
            </header>

            <%!-- Verification Step Tabs --%>
            <div class="mt-8">
              <div class="flex items-center justify-between pb-2">
                <h3 class={[
                  "text-xs font-semibold uppercase tracking-wider",
                  @theme == "dark" && "text-slate-400",
                  @theme == "light" && "text-slate-500"
                ]}>
                  Verification Steps
                </h3>
                <span class={[
                  "text-xs",
                  @theme == "dark" && "text-slate-500",
                  @theme == "light" && "text-slate-400"
                ]}>
                  Select step to view details
                </span>
              </div>

              <div class="no-scrollbar flex gap-2 overflow-x-auto pb-2">
                <button
                  :for={step <- @steps}
                  type="button"
                  phx-click="select_tab"
                  phx-value-tab={to_string(step.number)}
                  class={[
                    "flex shrink-0 items-center gap-2.5 rounded-xl border px-4 py-2.5 text-xs font-semibold transition",
                    @active_tab == to_string(step.number) &&
                      "border-blue-600 bg-blue-600 text-white shadow-md",
                    @active_tab != to_string(step.number) && step.completed? && @theme == "dark" &&
                      "border-emerald-500/40 bg-[#0e1626] text-emerald-400 hover:bg-slate-800",
                    @active_tab != to_string(step.number) && step.completed? && @theme == "light" &&
                      "border-emerald-500/40 bg-white text-emerald-600 hover:bg-slate-50",
                    @active_tab != to_string(step.number) && !step.completed? && @theme == "dark" &&
                      "border-slate-800 bg-[#0e1626] text-slate-400 hover:bg-slate-800",
                    @active_tab != to_string(step.number) && !step.completed? && @theme == "light" &&
                      "border-slate-200 bg-white text-slate-600 hover:bg-slate-50"
                  ]}
                >
                  <span class={[
                    "flex size-5 items-center justify-center rounded-full text-[10px] font-bold",
                    step.completed? && "bg-emerald-500 text-white",
                    step.status == "rejected" && "bg-rose-500 text-white",
                    !step.completed? && step.status != "rejected" && @theme == "dark" &&
                      "bg-slate-800 text-slate-300",
                    !step.completed? && step.status != "rejected" && @theme == "light" &&
                      "bg-slate-200 text-slate-700"
                  ]}>
                    <%= cond do %>
                      <% step.completed? -> %>
                        ✓
                      <% step.status == "rejected" -> %>
                        X
                      <% true -> %>
                        {step.number}
                    <% end %>
                  </span>
                  <span>{step.number}. {step.title}</span>
                </button>
              </div>
            </div>

            <%!-- Step-by-Step Sections --%>
            <main class="mt-6 flex-1 space-y-6 pb-28">
              <%!-- Step 1: Personal Details --%>
              <div
                :if={@active_tab == "1"}
                class={[
                  "rounded-2xl border p-5 transition-all sm:p-6",
                  @theme == "dark" && "border-slate-800 bg-[#0e1626] shadow-xl",
                  @theme == "light" && "border-slate-200 bg-white shadow-sm"
                ]}
              >
                <div class={[
                  "flex items-center justify-between border-b pb-3",
                  @theme == "dark" && "border-slate-800",
                  @theme == "light" && "border-slate-200"
                ]}>
                  <div class="flex items-center gap-2.5">
                    <h3 class={[
                      "text-lg font-bold",
                      @theme == "dark" && "text-white",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      Personal details
                    </h3>
                    <span
                      :if={has_value?(@landlord, :names)}
                      class="flex items-center text-emerald-500"
                    >
                      <.icon name="hero-check-circle-solid" class="size-5" />
                    </span>
                  </div>
                  <button type="button" class="text-xs font-semibold text-blue-600 hover:underline">
                    Edit
                  </button>
                </div>

                <div class="mt-4 grid grid-cols-1 gap-y-3.5 gap-x-8 text-sm sm:grid-cols-2">
                  <div class={[
                    "flex flex-col sm:flex-row sm:justify-between sm:border-b sm:pb-2",
                    @theme == "dark" && "sm:border-slate-800/60",
                    @theme == "light" && "sm:border-slate-100"
                  ]}>
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Category:
                    </span>
                    <span class={[
                      "font-medium capitalize",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :entity_type)}
                    </span>
                  </div>
                  <div class={[
                    "flex flex-col sm:flex-row sm:justify-between sm:border-b sm:pb-2",
                    @theme == "dark" && "sm:border-slate-800/60",
                    @theme == "light" && "sm:border-slate-100"
                  ]}>
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Name:
                    </span>
                    <span class={[
                      "font-medium",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :names)}
                    </span>
                  </div>
                  <div class={[
                    "flex flex-col sm:flex-row sm:justify-between sm:border-b sm:pb-2",
                    @theme == "dark" && "sm:border-slate-800/60",
                    @theme == "light" && "sm:border-slate-100"
                  ]}>
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Email:
                    </span>
                    <span class={[
                      "break-all font-medium",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :email)}
                    </span>
                  </div>
                  <div class={[
                    "flex flex-col sm:flex-row sm:justify-between sm:border-b sm:pb-2",
                    @theme == "dark" && "sm:border-slate-800/60",
                    @theme == "light" && "sm:border-slate-100"
                  ]}>
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Phone:
                    </span>
                    <span class={[
                      "font-medium",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :phone)}
                    </span>
                  </div>
                  <div class="flex flex-col sm:flex-row sm:justify-between">
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      WhatsApp:
                    </span>
                    <span class={[
                      "font-medium",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :whatsapp_phone)}
                    </span>
                  </div>
                  <div class="flex flex-col sm:flex-row sm:justify-between">
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Residence:
                    </span>
                    <span class={[
                      "font-medium",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :residence_location)}
                    </span>
                  </div>
                </div>
              </div>

              <%!-- Step 2: Identity Verification & Uploads --%>
              <div
                :if={@active_tab == "2"}
                class={[
                  "rounded-2xl border p-5 transition-all sm:p-6",
                  @theme == "dark" && "border-slate-800 bg-[#0e1626] shadow-xl",
                  @theme == "light" && "border-slate-200 bg-white shadow-sm"
                ]}
              >
                <div class={[
                  "flex items-center justify-between border-b pb-3",
                  @theme == "dark" && "border-slate-800",
                  @theme == "light" && "border-slate-200"
                ]}>
                  <div class="flex items-center gap-2.5">
                    <h3 class={[
                      "text-lg font-bold",
                      @theme == "dark" && "text-white",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      Identity verification
                    </h3>
                    <span
                      :if={has_value?(@landlord, :id_number)}
                      class="flex items-center text-emerald-500"
                    >
                      <.icon name="hero-check-circle-solid" class="size-5" />
                    </span>
                  </div>
                  <button type="button" class="text-xs font-semibold text-blue-600 hover:underline">
                    Edit
                  </button>
                </div>

                <div class="mt-4 grid grid-cols-1 gap-y-3.5 gap-x-8 text-sm sm:grid-cols-2">
                  <div class={[
                    "flex flex-col sm:flex-row sm:justify-between sm:border-b sm:pb-2",
                    @theme == "dark" && "sm:border-slate-800/60",
                    @theme == "light" && "sm:border-slate-100"
                  ]}>
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Doc type:
                    </span>
                    <span class={[
                      "font-medium",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :id_type)}
                    </span>
                  </div>
                  <div class={[
                    "flex flex-col sm:flex-row sm:justify-between sm:border-b sm:pb-2",
                    @theme == "dark" && "sm:border-slate-800/60",
                    @theme == "light" && "sm:border-slate-100"
                  ]}>
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Doc / ID no:
                    </span>
                    <span class={[
                      "font-medium",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :id_number)}
                    </span>
                  </div>
                  <div class="flex flex-col sm:flex-row sm:justify-between">
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      KRA PIN:
                    </span>
                    <span class={[
                      "font-medium uppercase",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :kra_pin)}
                    </span>
                  </div>
                  <div class="flex flex-col sm:flex-row sm:justify-between">
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Uploads status:
                    </span>
                    <span class="font-medium text-emerald-500">
                      {if has_doc?(@landlord, "id_front") or has_value?(@landlord, :id_front_url),
                        do: "Front attached, ",
                        else: ""}
                      {if has_doc?(@landlord, "id_back") or has_value?(@landlord, :id_back_url),
                        do: "Back attached",
                        else: "Pending uploads"}
                    </span>
                  </div>
                </div>

                <%!-- Identity Document Image Previews --%>
                <div class={[
                  "mt-6 border-t pt-4",
                  @theme == "dark" && "border-slate-800",
                  @theme == "light" && "border-slate-200"
                ]}>
                  <h4 class={[
                    "mb-3 text-xs font-semibold uppercase tracking-wider",
                    @theme == "dark" && "text-slate-400",
                    @theme == "light" && "text-slate-500"
                  ]}>
                    Uploaded Identity Pictures
                  </h4>
                  <div class="grid grid-cols-1 gap-4 sm:grid-cols-3">
                    <.doc_card
                      title="ID Front Picture"
                      url={get_doc_url(@landlord, :id_front_url, "id_front")}
                      theme={@theme}
                    />
                    <.doc_card
                      title="ID Back Picture"
                      url={get_doc_url(@landlord, :id_back_url, "id_back")}
                      theme={@theme}
                    />
                    <.doc_card
                      title="KRA PIN Certificate"
                      url={get_doc_url(@landlord, :kra_doc_url, "kra_doc")}
                      theme={@theme}
                    />
                  </div>
                </div>
              </div>

              <%!-- Step 3: Property Details & Uploads --%>
              <div
                :if={@active_tab == "3"}
                class={[
                  "rounded-2xl border p-5 transition-all sm:p-6",
                  @theme == "dark" && "border-slate-800 bg-[#0e1626] shadow-xl",
                  @theme == "light" && "border-slate-200 bg-white shadow-sm"
                ]}
              >
                <div class={[
                  "flex items-center justify-between border-b pb-3",
                  @theme == "dark" && "border-slate-800",
                  @theme == "light" && "border-slate-200"
                ]}>
                  <div class="flex items-center gap-2.5">
                    <h3 class={[
                      "text-lg font-bold",
                      @theme == "dark" && "text-white",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      Property details
                    </h3>
                    <span
                      :if={has_value?(@landlord, :property_name)}
                      class="flex items-center text-emerald-500"
                    >
                      <.icon name="hero-check-circle-solid" class="size-5" />
                    </span>
                  </div>
                  <button type="button" class="text-xs font-semibold text-blue-600 hover:underline">
                    Edit
                  </button>
                </div>

                <div class="mt-4 grid grid-cols-1 gap-y-3.5 gap-x-8 text-sm sm:grid-cols-2">
                  <div class={[
                    "flex flex-col sm:flex-row sm:justify-between sm:border-b sm:pb-2",
                    @theme == "dark" && "sm:border-slate-800/60",
                    @theme == "light" && "sm:border-slate-100"
                  ]}>
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Intent:
                    </span>
                    <span class={[
                      "font-medium capitalize",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :listing_purpose)}
                    </span>
                  </div>
                  <div class={[
                    "flex flex-col sm:flex-row sm:justify-between sm:border-b sm:pb-2",
                    @theme == "dark" && "sm:border-slate-800/60",
                    @theme == "light" && "sm:border-slate-100"
                  ]}>
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Property name:
                    </span>
                    <span class={[
                      "font-medium",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :property_name)}
                    </span>
                  </div>
                  <div class={[
                    "flex flex-col sm:flex-row sm:justify-between sm:border-b sm:pb-2",
                    @theme == "dark" && "sm:border-slate-800/60",
                    @theme == "light" && "sm:border-slate-100"
                  ]}>
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Location:
                    </span>
                    <span class={[
                      "font-medium",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :property_location)}
                    </span>
                  </div>
                  <div class={[
                    "flex flex-col sm:flex-row sm:justify-between sm:border-b sm:pb-2",
                    @theme == "dark" && "sm:border-slate-800/60",
                    @theme == "light" && "sm:border-slate-100"
                  ]}>
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Ownership type:
                    </span>
                    <span class={[
                      "font-medium",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :ownership_type)}
                    </span>
                  </div>
                  <div class="flex flex-col sm:flex-row sm:justify-between">
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Title / LR no:
                    </span>
                    <span class={[
                      "font-medium",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :lr_number)}
                    </span>
                  </div>
                  <div class="flex flex-col sm:flex-row sm:justify-between">
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Total units:
                    </span>
                    <span class={[
                      "font-medium",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :total_units)}
                    </span>
                  </div>
                </div>

                <%!-- Property Ownership Document Picture --%>
                <div class={[
                  "mt-6 border-t pt-4",
                  @theme == "dark" && "border-slate-800",
                  @theme == "light" && "border-slate-200"
                ]}>
                  <h4 class={[
                    "mb-3 text-xs font-semibold uppercase tracking-wider",
                    @theme == "dark" && "text-slate-400",
                    @theme == "light" && "text-slate-500"
                  ]}>
                    Ownership Document Picture
                  </h4>
                  <div class="max-w-sm">
                    <.doc_card
                      title="Proof of Ownership / Title Deed"
                      url={get_doc_url(@landlord, :ownership_doc_url, "ownership_doc")}
                      theme={@theme}
                    />
                  </div>
                </div>
              </div>

              <%!-- Step 4: Billing & Payment --%>
              <div
                :if={@active_tab == "4"}
                class={[
                  "rounded-2xl border p-5 transition-all sm:p-6",
                  @theme == "dark" && "border-slate-800 bg-[#0e1626] shadow-xl",
                  @theme == "light" && "border-slate-200 bg-white shadow-sm"
                ]}
              >
                <div class={[
                  "flex items-center justify-between border-b pb-3",
                  @theme == "dark" && "border-slate-800",
                  @theme == "light" && "border-slate-200"
                ]}>
                  <div class="flex items-center gap-2.5">
                    <h3 class={[
                      "text-lg font-bold",
                      @theme == "dark" && "text-white",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      Billing & payment
                    </h3>
                    <span
                      :if={has_value?(@landlord, :billing_method)}
                      class="flex items-center text-emerald-500"
                    >
                      <.icon name="hero-check-circle-solid" class="size-5" />
                    </span>
                  </div>
                  <button type="button" class="text-xs font-semibold text-blue-600 hover:underline">
                    Edit
                  </button>
                </div>

                <div class="mt-4 grid grid-cols-1 gap-y-3.5 gap-x-8 text-sm sm:grid-cols-2">
                  <div class="flex flex-col sm:flex-row sm:justify-between">
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Billing method:
                    </span>
                    <span class={[
                      "font-medium",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :billing_method)}
                    </span>
                  </div>
                  <div class="flex flex-col sm:flex-row sm:justify-between">
                    <span class={if @theme == "dark", do: "text-slate-400", else: "text-slate-500"}>
                      Billing phone:
                    </span>
                    <span class={[
                      "font-medium",
                      @theme == "dark" && "text-slate-100",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      {detail(@landlord, :billing_phone)}
                    </span>
                  </div>
                </div>
              </div>

              <%!-- Step 5: Final Approval --%>
              <div
                :if={@active_tab == "5"}
                id="landlord-final-approval-step"
                class={[
                  "rounded-2xl border p-5 transition-all sm:p-6",
                  @theme == "dark" && "border-slate-800 bg-[#0e1626] shadow-xl",
                  @theme == "light" && "border-slate-200 bg-white shadow-sm"
                ]}
              >
                <div class={[
                  "flex items-center justify-between border-b pb-3",
                  @theme == "dark" && "border-slate-800",
                  @theme == "light" && "border-slate-200"
                ]}>
                  <div class="flex items-center gap-2.5">
                    <h3 class={[
                      "text-lg font-bold",
                      @theme == "dark" && "text-white",
                      @theme == "light" && "text-slate-900"
                    ]}>
                      Final approval
                    </h3>
                    <span
                      :if={@landlord.verification_status == "approved"}
                      class="flex items-center text-emerald-500"
                    >
                      <.icon name="hero-check-circle-solid" class="size-5" />
                    </span>
                    <span
                      :if={@landlord.verification_status == "rejected"}
                      class="flex items-center text-rose-500"
                    >
                      <.icon name="hero-x-circle" class="size-5" />
                    </span>
                  </div>
                </div>

                <div class="mt-4 space-y-3 text-sm">
                  <p class={[
                    @theme == "dark" && "text-slate-300",
                    @theme == "light" && "text-slate-700"
                  ]}>
                    <%= case @landlord.verification_status do %>
                      <% "approved" -> %>
                        Your account has been verified successfully for sharing properties marked for {@landlord.listing_purpose ||
                          "your selected purpose"}.
                      <% "rejected" -> %>
                        Your verification was not approved yet. Please check the sections marked with X and the support chat for what needs to be corrected.
                      <% "inquired" -> %>
                        The admin has asked for clarification. Open verification support to see what needs attention.
                      <% _ -> %>
                        Your final approval is still pending while the admin reviews the submitted documents.
                    <% end %>
                  </p>

                  <button
                    :if={@landlord.verification_status == "approved"}
                    id="continue-to-house"
                    type="button"
                    phx-click="continue_to_house"
                    class="inline-flex items-center gap-2 rounded-xl bg-emerald-600 px-4 py-2 text-xs font-semibold text-white shadow-sm transition hover:bg-emerald-700"
                  >
                    <.icon name="hero-arrow-right-circle" class="size-4" />
                    <span>Continue to House</span>
                  </button>
                </div>
              </div>
            </main>

            <div
              :if={@show_verified_modal}
              id="landlord-approved-modal"
              class="fixed inset-0 z-50 flex items-center justify-center p-4"
            >
              <div class="fixed inset-0 bg-slate-950/70 backdrop-blur-sm"></div>
              <div class={[
                "relative z-10 w-full max-w-md rounded-2xl border p-6 text-center shadow-2xl",
                @theme == "dark" && "border-slate-800 bg-[#0e1626]",
                @theme == "light" && "border-slate-200 bg-white"
              ]}>
                <div class="mx-auto flex size-14 items-center justify-center rounded-full bg-emerald-500/10 text-emerald-600">
                  <.icon name="hero-check-circle-solid" class="size-9" />
                </div>
                <h3 class={[
                  "mt-4 text-lg font-bold",
                  @theme == "dark" && "text-white",
                  @theme == "light" && "text-slate-900"
                ]}>
                  Your account has been verified successfully
                </h3>
                <p class={[
                  "mt-2 text-sm",
                  @theme == "dark" && "text-slate-300",
                  @theme == "light" && "text-slate-600"
                ]}>
                  You can now share properties for {@landlord.listing_purpose ||
                    "your selected purpose"}. Continue and set up your password.
                </p>
                <button
                  id="approved-modal-continue"
                  type="button"
                  phx-click="continue_to_house"
                  class="mt-5 inline-flex w-full items-center justify-center gap-2 rounded-xl bg-emerald-600 px-4 py-3 text-sm font-semibold text-white shadow-sm transition hover:bg-emerald-700"
                >
                  <.icon name="hero-home-modern" class="size-5" />
                  <span>Create password</span>
                </button>
              </div>
            </div>

            <%!-- Responsive Floating Chat Button --%>
            <div class="fixed bottom-[max(1rem,env(safe-area-inset-bottom))] right-4 z-40 sm:bottom-[max(1.5rem,env(safe-area-inset-bottom))] sm:right-6">
              <button
                type="button"
                phx-click="toggle_chat"
                class="flex items-center gap-2 rounded-full bg-blue-600 px-4 py-3 text-xs font-bold text-white shadow-lg transition hover:bg-blue-700 active:scale-95 sm:px-5 sm:py-3.5 sm:text-sm"
              >
                <.icon name="hero-chat-bubble-left-right" class="size-5 sm:size-6" />
                <span>Verification Support</span>
                <span
                  :if={unread_message_count(@unread_messages) > 0}
                  class="flex min-w-5 items-center justify-center rounded-full bg-rose-500 px-1.5 py-0.5 text-[10px] font-extrabold leading-none text-white"
                  aria-label={"#{unread_message_count(@unread_messages)} unread messages"}
                >
                  {unread_message_count(@unread_messages)}
                </span>
              </button>
            </div>

            <%!-- Verification Support Chat Modal --%>
            <div
              :if={@show_chat}
              class="fixed inset-0 z-50 flex flex-col justify-end sm:items-end sm:p-6"
            >
              <div
                class="fixed inset-0 bg-slate-900/60 backdrop-blur-sm transition-opacity"
                phx-click="toggle_chat"
              >
              </div>

              <div class={[
                "relative z-10 flex h-[85vh] max-h-[550px] w-full flex-col overflow-hidden rounded-t-2xl border shadow-2xl sm:h-[500px] sm:w-[420px] sm:rounded-2xl",
                @theme == "dark" && "border-slate-800 bg-[#0e1626]",
                @theme == "light" && "border-slate-200 bg-white"
              ]}>
                <%!-- Header --%>
                <div class={[
                  "flex items-center justify-between border-b px-4 py-3",
                  @theme == "dark" && "border-slate-800 bg-[#131d31]",
                  @theme == "light" && "border-slate-200 bg-slate-50"
                ]}>
                  <div class="flex items-center gap-3">
                    <div class="flex size-8 items-center justify-center rounded-full bg-blue-600/10 text-blue-600">
                      <.icon name="hero-user-check" class="size-4" />
                    </div>
                    <div>
                      <h4 class={[
                        "text-xs font-bold sm:text-sm",
                        @theme == "dark" && "text-white",
                        @theme == "light" && "text-slate-900"
                      ]}>
                        Verification Support
                      </h4>
                      <p class="text-[10px] font-medium text-emerald-500">Direct Message Admin</p>
                    </div>
                  </div>
                  <button
                    type="button"
                    phx-click="toggle_chat"
                    class={[
                      "rounded-lg p-1.5 transition",
                      @theme == "dark" && "text-slate-400 hover:bg-slate-800 hover:text-white",
                      @theme == "light" && "text-slate-500 hover:bg-slate-200 hover:text-slate-800"
                    ]}
                  >
                    <.icon name="hero-x-mark" class="size-5" />
                  </button>
                </div>

                <%!-- Contextual message tabs --%>
                <div
                  :if={@chat_sections != []}
                  class={[
                    "flex shrink-0 gap-2 overflow-x-auto border-b px-3 py-2.5",
                    @theme == "dark" && "border-slate-800 bg-[#0e1626]",
                    @theme == "light" && "border-slate-200 bg-white"
                  ]}
                  role="tablist"
                  aria-label="Message sections"
                >
                  <button
                    :for={section <- @chat_sections}
                    type="button"
                    role="tab"
                    aria-selected={@active_chat_section == section}
                    phx-click="select_chat_section"
                    phx-value-section={section}
                    class={[
                      "inline-flex shrink-0 items-center gap-2 rounded-full border px-3 py-1.5 text-xs font-semibold transition",
                      @active_chat_section == section &&
                        "border-emerald-500 bg-emerald-500/10 text-emerald-600",
                      @active_chat_section != section && @theme == "dark" &&
                        "border-slate-700 text-slate-300 hover:border-slate-500",
                      @active_chat_section != section && @theme == "light" &&
                        "border-slate-200 text-slate-600 hover:border-slate-400"
                    ]}
                  >
                    {section}
                    <span
                      :if={Map.get(@unread_messages, section, 0) > 0}
                      class="flex size-4 items-center justify-center rounded-full bg-rose-500 text-[9px] font-bold text-white"
                    >
                      {Map.get(@unread_messages, section)}
                    </span>
                  </button>
                </div>

                <%!-- Messages List --%>
                <div class="flex-1 space-y-3 overflow-y-auto p-4">
                  <div
                    :for={msg <- Enum.filter(@chat_messages, &(&1.section == @active_chat_section))}
                    class={[
                      "flex flex-col max-w-[88%]",
                      msg.sender == "landlord" && "ml-auto items-end",
                      msg.sender != "landlord" && "mr-auto items-start"
                    ]}
                  >
                    <span class={[
                      "mb-1 text-[10px]",
                      @theme == "dark" && "text-slate-400",
                      @theme == "light" && "text-slate-500"
                    ]}>
                      {msg.author} • {msg.time}
                    </span>
                    <div class={[
                      "rounded-2xl px-3.5 py-2 text-xs leading-relaxed sm:text-sm",
                      msg.sender == "landlord" && "bg-blue-600 text-white rounded-br-none",
                      msg.sender != "landlord" && @theme == "dark" &&
                        "bg-slate-800 text-slate-200 border border-slate-700 rounded-bl-none",
                      msg.sender != "landlord" && @theme == "light" &&
                        "bg-slate-100 text-slate-800 border border-slate-200 rounded-bl-none"
                    ]}>
                      <p>{msg.text}</p>
                    </div>
                  </div>
                  <p
                    :if={
                      Enum.empty?(Enum.filter(@chat_messages, &(&1.section == @active_chat_section)))
                    }
                    class={[
                      "py-8 text-center text-xs",
                      @theme == "dark" && "text-slate-400",
                      @theme == "light" && "text-slate-500"
                    ]}
                  >
                    No messages in this section yet.
                  </p>
                </div>

                <%!-- Input Form --%>
                <form
                  phx-submit="send_message"
                  class={[
                    "border-t p-3",
                    @theme == "dark" && "border-slate-800 bg-[#090d16]",
                    @theme == "light" && "border-slate-200 bg-slate-50"
                  ]}
                >
                  <div class="flex items-center gap-2">
                    <input
                      type="text"
                      name="message"
                      value={@message_text}
                      phx-change="update_message"
                      placeholder="Type a message to admin..."
                      class={[
                        "flex-1 rounded-xl border px-3 py-2 text-xs focus:border-blue-600 focus:outline-none",
                        @theme == "dark" &&
                          "border-slate-700 bg-[#0e1626] text-white placeholder-slate-500",
                        @theme == "light" &&
                          "border-slate-300 bg-white text-slate-900 placeholder-slate-400"
                      ]}
                    />
                    <button
                      type="submit"
                      class="rounded-xl bg-blue-600 p-2 text-white transition hover:bg-blue-700"
                    >
                      <.icon name="hero-paper-airplane" class="size-4" />
                    </button>
                  </div>
                </form>
              </div>
            </div>
          </div>
        </div>
      </section>
    </Layouts.app>
    """
  end

  # Sub-component for Document Display
  defp doc_card(assigns) do
    ~H"""
    <div class={[
      "overflow-hidden rounded-xl border p-3 text-xs transition",
      @theme == "dark" && "border-slate-800 bg-[#090d16] hover:border-slate-700",
      @theme == "light" && "border-slate-200 bg-slate-50 hover:border-slate-300"
    ]}>
      <div class="mb-2 flex items-center justify-between gap-2">
        <div class="flex min-w-0 items-center gap-1.5">
          <div :if={@url} class="shrink-0 text-emerald-500">
            <.icon name="hero-check-circle" class="size-4" />
          </div>
          <p class={[
            "truncate font-medium",
            @theme == "dark" && "text-slate-200",
            @theme == "light" && "text-slate-800"
          ]}>
            {@title}
          </p>
        </div>

        <span
          :if={@url}
          class="rounded bg-emerald-500/10 px-1.5 py-0.5 text-[10px] font-semibold text-emerald-500"
        >
          Active
        </span>
        <span
          :if={!@url}
          class={[
            "rounded px-1.5 py-0.5 text-[10px]",
            @theme == "dark" && "bg-slate-800 text-slate-400",
            @theme == "light" && "bg-slate-200 text-slate-500"
          ]}
        >
          Missing
        </span>
      </div>

      <div :if={@url} class="mt-2 space-y-2">
        <div class={[
          "group relative overflow-hidden rounded-lg border",
          @theme == "dark" && "border-slate-800 bg-slate-900",
          @theme == "light" && "border-slate-200 bg-white"
        ]}>
          <img
            src={@url}
            alt={@title}
            class="h-32 w-full object-cover transition-transform duration-300 group-hover:scale-105 sm:h-36"
            loading="lazy"
          />
        </div>

        <div class="flex items-center justify-between pt-1">
          <a
            href={@url}
            target="_blank"
            rel="noopener noreferrer"
            class="inline-flex items-center gap-1 font-medium text-blue-600 hover:underline"
          >
            <.icon name="hero-arrow-top-right-on-square" class="size-3.5" /> View in new window
          </a>
        </div>
      </div>

      <p :if={!@url} class="mt-1 text-[11px] text-slate-400">
        No picture uploaded.
      </p>
    </div>
    """
  end

  defp current_landlord(params, socket) do
    token = params["token"] || params["landlord"]

    cond do
      is_binary(token) ->
        case Phoenix.Token.verify(HomeWeb.Endpoint, @process_token_salt, token, max_age: 604_800) do
          {:ok, landlord_id} -> Accounts.get_landlord_with_documents(landlord_id)
          {:error, _reason} -> nil
        end

      socket.assigns[:current_scope] ->
        case socket.assigns.current_scope do
          %{user: %{id: user_id, role: "landlord"}} -> Accounts.get_landlord_by_user_id(user_id)
          _scope -> nil
        end

      true ->
        nil
    end
  end

  defp build_verification_steps(nil), do: []

  defp build_verification_steps(landlord) do
    [
      %{
        number: 1,
        title: "Personal details",
        completed?: landlord.personal_details_status == "approved",
        status: landlord.personal_details_status
      },
      %{
        number: 2,
        title: "Identity verification",
        completed?: landlord.identity_status == "approved",
        status: landlord.identity_status
      },
      %{
        number: 3,
        title: "Property details",
        completed?: landlord.property_status == "approved",
        status: landlord.property_status
      },
      %{
        number: 4,
        title: "Billing & payment",
        completed?: landlord.billing_status == "approved",
        status: landlord.billing_status
      },
      %{
        number: 5,
        title: "Final approval",
        completed?: landlord.verification_status == "approved",
        status: landlord.verification_status
      }
    ]
  end

  defp chat_messages_for_landlord(nil), do: []

  defp chat_messages_for_landlord(landlord) do
    landlord
    |> Map.get(:admin_notes, %{})
    |> notes_to_chat_messages()
  end

  defp chat_sections(messages) do
    (@verification_chat_sections ++ Enum.map(messages, & &1.section))
    |> Enum.uniq()
  end

  defp unread_message_counts(messages) do
    messages
    |> Enum.filter(&(&1.sender == "admin" and not &1.read_by_landlord))
    |> Enum.frequencies_by(& &1.section)
  end

  defp unread_message_count(unread_messages) do
    Enum.sum(Map.values(unread_messages))
  end

  defp latest_unread_section(unread_messages, sections) do
    sections
    |> Enum.reverse()
    |> Enum.find(&(Map.get(unread_messages, &1, 0) > 0))
  end

  defp mark_chat_section_read(socket, section) do
    socket = assign(socket, :active_chat_section, section)

    case socket.assigns.landlord do
      nil ->
        socket

      landlord ->
        case Accounts.mark_section_messages_read(landlord, section, "landlord") do
          {:ok, updated_landlord} ->
            chat_messages = chat_messages_for_landlord(updated_landlord)
            chat_sections = chat_sections(chat_messages)
            unread_messages = unread_message_counts(chat_messages)

            socket
            |> assign(:landlord, updated_landlord)
            |> assign(:chat_messages, chat_messages)
            |> assign(:chat_sections, chat_sections)
            |> assign(:unread_messages, unread_messages)
            |> assign(
              :latest_unread_section,
              latest_unread_section(unread_messages, chat_sections)
            )

          {:error, _changeset} ->
            socket
        end
    end
  end

  defp notes_to_chat_messages(notes) when is_map(notes) do
    notes
    |> Enum.flat_map(fn {section, entry} ->
      section_title = human_section(section)

      cond do
        is_list(entry) ->
          Enum.map(entry, &note_message(section_title, &1))

        is_binary(entry) and entry != "" ->
          [
            note_message(section_title, %{
              "sender" => "admin",
              "text" => entry,
              "time" => "Earlier"
            })
          ]

        true ->
          []
      end
    end)
  end

  defp notes_to_chat_messages(_notes), do: []

  defp note_message(section, %{"text" => text} = message) do
    sender = Map.get(message, "sender", "admin")

    %{
      sender: sender,
      author: if(sender == "landlord", do: "You", else: "Admin Verification Team"),
      section: section,
      time: Map.get(message, "time", "Earlier"),
      text: text,
      read_by_landlord:
        Map.get(message, "read_by_landlord", Map.get(message, :read_by_landlord, false))
    }
  end

  defp note_message(section, message) when is_map(message) do
    note_message(section, %{
      "sender" => Map.get(message, :sender, "admin"),
      "text" => Map.get(message, :text, ""),
      "time" => Map.get(message, :time, "Earlier")
    })
  end

  defp latest_admin_section(messages) do
    messages
    |> Enum.reverse()
    |> Enum.find(&(&1.sender == "admin"))
    |> case do
      %{section: section} when is_binary(section) and section != "" -> section
      _ -> "General"
    end
  end

  defp human_section(section) do
    section
    |> to_string()
    |> String.replace("_", " ")
    |> String.split(" ", trim: true)
    |> Enum.map_join(" ", &String.capitalize/1)
  end

  defp greeting do
    hour =
      DateTime.utc_now()
      |> DateTime.add(3, :hour)
      |> Map.fetch!(:hour)

    cond do
      hour < 12 -> "Good morning"
      hour < 17 -> "Good afternoon"
      true -> "Good evening"
    end
  end

  defp first_name(nil), do: nil

  defp first_name(landlord) do
    landlord.names
    |> to_string()
    |> String.split(" ", trim: true)
    |> List.first()
  end

  defp get_doc_url(nil, _field, _type), do: nil

  defp get_doc_url(landlord, field, type) do
    direct_url = Map.get(landlord, field)

    if direct_url not in [nil, ""] do
      direct_url
    else
      case Enum.find(landlord.documents || [], &(&1.document_type == type)) do
        doc when is_map(doc) ->
          url = Map.get(doc, :file_url) || Map.get(doc, :url)
          if url not in [nil, ""], do: url, else: nil

        _ ->
          nil
      end
    end
  end

  defp detail(nil, _field), do: "Pending"

  defp detail(landlord, field) do
    case Map.get(landlord, field) do
      value when value in [nil, ""] -> "Pending"
      value -> to_string(value)
    end
  end

  defp has_value?(nil, _field), do: false
  defp has_value?(map, field), do: Map.get(map, field) not in [nil, ""]

  defp has_doc?(nil, _type), do: false

  defp has_doc?(landlord, type) do
    Enum.any?(landlord.documents || [], fn doc ->
      doc.document_type == type and
        (Map.get(doc, :file_url) not in [nil, ""] or Map.get(doc, :url) not in [nil, ""])
    end)
  end
end
