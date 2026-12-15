defmodule HomeWeb.Text.Client do
  use HomeWeb, :live_view

  @impl true
  def mount(_params, _session, socket) do
    properties = Home.Properties.list_public_properties() |> Enum.map(&public_property/1)
    current_scope = Map.get(socket.assigns, :current_scope)

    user =
      case current_scope do
        %Home.Accounts.Scope{user: %Home.Accounts.User{} = user} -> user
        _ -> nil
      end

    theme = if Map.get(socket.assigns, :theme) in ["dark", :dark], do: :dark, else: :light
    user_name = if user, do: user.names || "there", else: "there"
    user_name = if user_name == "there" and user, do: user.email |> String.split("@") |> hd(), else: user_name
    avatar_url = if user, do: user.avatar_url, else: nil
    greeting = greeting()
    storage_key = if user, do: "home-saved-properties-#{user.id}", else: "home-saved-properties-guest"

    {:ok,
     assign(socket,
       theme: theme,
       active_tab: :home,
       selected_property_id: nil,
       selected_property_image_index: 0,
       unit_filter: :all,
       map_mode: :map,
       map_expanded: false,
       booked_unit_ids: [],
       saved_property_ids: [],
       saved_storage_key: storage_key,
       user_name: user_name,
       avatar_url: avatar_url,
       greeting: greeting,
       user_initials: user_initials(user_name),
       user_location: nil,
       user_location_status: :loading,
       search_open: false,
       search_query: "",
       property_type: :all,
       properties: properties
     )}
  end

  @impl true
  def handle_event("select_property", %{"id" => id}, socket) do
    {:noreply,
     assign(socket,
       selected_property_id: id,
       selected_property_image_index: 0,
       unit_filter: :all
     )}
  end

  def handle_event("select_property_photo", %{"house_id" => house_id, "index" => index}, socket) do
    with true <- to_string(socket.assigns.selected_property_id) == house_id,
         {index, ""} <- Integer.parse(index),
         property when not is_nil(property) <-
           Enum.find(socket.assigns.properties, &(to_string(&1.id) == house_id)),
         true <- index >= 0 and index < length(property.images) do
      {:noreply, assign(socket, :selected_property_image_index, index)}
    else
      _ -> {:noreply, put_flash(socket, :error, "Property photo could not be found.")}
    end
  end

  def handle_event("back_to_home", _params, socket) do
    {:noreply,
     assign(socket,
       selected_property_id: nil,
       selected_property_image_index: 0,
       active_tab: :home
     )}
  end

  def handle_event("set_tab", %{"tab" => "home"}, socket) do
    {:noreply, assign(socket, active_tab: :home, selected_property_id: nil)}
  end

  def handle_event("set_tab", %{"tab" => "saved"}, socket) do
    {:noreply, assign(socket, active_tab: :saved, selected_property_id: nil)}
  end

  def handle_event("set_tab", %{"tab" => "booked"}, socket) do
    {:noreply, assign(socket, active_tab: :booked, selected_property_id: nil)}
  end

  def handle_event("set_tab", %{"tab" => "inquiries"}, socket) do
    {:noreply, assign(socket, active_tab: :inquiries, selected_property_id: nil)}
  end

  def handle_event("filter_property_type", %{"type" => "all"}, socket), do: {:noreply, assign(socket, property_type: :all)}
  def handle_event("filter_property_type", %{"type" => "airbnb"}, socket), do: {:noreply, assign(socket, property_type: :airbnb)}
  def handle_event("filter_property_type", %{"type" => "rent"}, socket), do: {:noreply, assign(socket, property_type: :rent)}
  def handle_event("filter_property_type", %{"type" => "buy"}, socket), do: {:noreply, assign(socket, property_type: :buy)}

  def handle_event("restore_theme", %{"theme" => "dark"}, socket) do
    {:noreply, assign(socket, theme: :dark)}
  end

  def handle_event("restore_theme", %{"theme" => "light"}, socket) do
    {:noreply, assign(socket, theme: :light)}
  end

  def handle_event("restore_saved_properties", %{"ids" => ids}, socket) when is_list(ids) do
    valid_ids = Enum.map(socket.assigns.properties, & &1.id)
    saved_ids = ids |> Enum.filter(&(is_binary(&1) and &1 in valid_ids)) |> Enum.uniq()
    {:noreply, assign(socket, saved_property_ids: saved_ids)}
  end

  def handle_event("toggle_saved_property", %{"id" => id}, socket) do
    if Enum.any?(socket.assigns.properties, &(&1.id == id)) do
      saved_ids =
        if id in socket.assigns.saved_property_ids do
          List.delete(socket.assigns.saved_property_ids, id)
        else
          [id | socket.assigns.saved_property_ids]
        end

      socket =
        socket
        |> assign(saved_property_ids: saved_ids)
        |> push_event("persist_saved_properties", %{ids: saved_ids})

      {:noreply, socket}
    else
      {:noreply, put_flash(socket, :error, "That property is no longer available.")}
    end
  end

  def handle_event("update_user_location", %{"latitude" => latitude, "longitude" => longitude}, socket)
      when is_number(latitude) and latitude >= -90 and latitude <= 90 and is_number(longitude) and
             longitude >= -180 and longitude <= 180 do
    location = %{latitude: latitude, longitude: longitude}

    {:noreply,
     assign(socket,
       user_location: location,
       user_location_status: :available,
       user_location_label: format_location(location)
     )}
  end

  def handle_event("user_location_unavailable", _params, socket) do
    {:noreply,
     assign(socket,
       user_location: nil,
       user_location_status: :unavailable,
       user_location_label: "Location unavailable"
     )}
  end

  def handle_event("filter_units", %{"filter" => "all"}, socket), do: {:noreply, assign(socket, unit_filter: :all)}
  def handle_event("filter_units", %{"filter" => "available"}, socket), do: {:noreply, assign(socket, unit_filter: :available)}
  def handle_event("filter_units", %{"filter" => "unavailable"}, socket), do: {:noreply, assign(socket, unit_filter: :unavailable)}

  def handle_event("toggle_map_mode", _params, socket) do
    next_mode = if socket.assigns.map_mode == :map, do: :balance, else: :map
    {:noreply, assign(socket, map_mode: next_mode)}
  end

  def handle_event("toggle_map_expand", _params, socket) do
    {:noreply, assign(socket, map_expanded: !socket.assigns.map_expanded)}
  end

  def handle_event("toggle_search", _params, socket) do
    {:noreply, assign(socket, search_open: !socket.assigns.search_open, search_query: "")}
  end

  def handle_event("search", %{"query" => query}, socket) do
    {:noreply, assign(socket, search_query: query)}
  end

  def handle_event("book_unit", %{"id" => unit_id}, socket) do
    booked =
      if Enum.any?(socket.assigns.booked_unit_ids, &(to_string(&1) == unit_id)) do
        socket.assigns.booked_unit_ids
      else
        [unit_id | socket.assigns.booked_unit_ids]
      end

    {:noreply,
     socket
     |> assign(booked_unit_ids: booked)
     |> put_flash(:info, "Unit booked! Keyless entry instructions updated.")}
  end

  @impl true
  def render(assigns) do
    selected_property =
      Enum.find(assigns.properties, &(to_string(&1.id) == to_string(assigns.selected_property_id)))

    filtered_properties =
      if assigns.search_query == "" do
        assigns.properties
      else
        q = String.downcase(assigns.search_query)

        Enum.filter(assigns.properties, fn p ->
          String.contains?(String.downcase(p.name), q) ||
            String.contains?(String.downcase(p.address), q)
        end)
      end

    filtered_properties =
      case assigns.property_type do
        :all -> filtered_properties
        type -> Enum.filter(filtered_properties, fn property -> Enum.any?(property.purpose_keys, &(String.downcase(to_string(&1)) == to_string(type))) end)
      end

    saved_properties =
      Enum.filter(assigns.properties, &(&1.id in assigns.saved_property_ids))

    assigns =
      assigns
      |> assign(:selected_property, selected_property)
      |> assign(:filtered_properties, filtered_properties)
      |> assign(:saved_properties, saved_properties)

    ~H"""
    <div
      id="client-home"
      phx-hook="HouseFinder"
      data-saved-key={@saved_storage_key}
      class={[
      "min-h-screen font-sans transition-colors duration-200 pb-20 md:pb-12",
      if(@theme == :dark,
        do: "bg-[#0B121E] text-[#F1F5F9]",
        else: "bg-[#FAF6F0] text-[#0F1E2E]"
      )
    ]}
    >
      <%!-- TOP HEADER BAR --%>
      <header class={[
        "sticky top-0 z-30 border-b transition-colors",
        if(@theme == :dark,
          do: "bg-[#0F172A]/95 border-[#1E293B] backdrop-blur",
          else: "bg-[#FFFFFF]/95 border-[#EAE2D6] backdrop-blur"
        )
      ]}>
        <div class="max-w-6xl mx-auto px-4 sm:px-6 h-16 grid grid-cols-[1fr_auto_1fr] items-center gap-3">
          <%!-- Left: User Profile (or Mobile Back Button on Property Detail) --%>
          <div class="flex items-center gap-3">
            <%= if @selected_property do %>
              <button
                phx-click="back_to_home"
                class={[
                  "md:hidden w-9 h-9 rounded-full flex items-center justify-center border transition",
                  if(@theme == :dark,
                    do: "bg-[#162032] border-[#26354D] text-slate-200",
                    else: "bg-[#F5EFE6] border-[#E6DDD0] text-[#0F1E2E]"
                  )
                ]}
                aria-label="Back to Home"
              >
                <svg
                  class="w-4 h-4"
                  fill="none"
                  stroke="currentColor"
                  stroke-width="2"
                  viewBox="0 0 24 24"
                >
                  <path stroke-linecap="round" stroke-linejoin="round" d="M15 19l-7-7 7-7" />
                </svg>
              </button>
              <div class="md:hidden">
                <h1 class="font-serif font-bold text-base leading-tight">
                  {@selected_property.name}
                </h1>
                <p class="text-[11px] opacity-70">
                  {@selected_property.address} · {@selected_property.total_units} total units
                </p>
              </div>
            <% end %>

            <div class={[
              "items-center gap-3",
              if(@selected_property, do: "hidden md:flex", else: "flex")
            ]}>
              <div class="relative">
                <div :if={is_binary(@avatar_url) and @avatar_url != ""} class="h-9 w-9 overflow-hidden rounded-full ring-2 ring-[#E2D8C8]">
                  <img src={@avatar_url} alt={@user_name} class="h-full w-full object-cover" referrerpolicy="no-referrer" />
                </div>
                <div :if={is_nil(@avatar_url) or @avatar_url == ""} class={[
                  "w-9 h-9 rounded-full ring-2 flex items-center justify-center text-xs font-bold",
                  if(@theme == :dark,
                    do: "bg-[#182438] ring-[#334155] text-slate-100",
                    else: "bg-[#F5EFE6] ring-[#E2D8C8] text-[#0F1E2E]"
                  )
                ]}>
                  {@user_initials}
                </div>
                <span class="md:hidden absolute -bottom-0.5 -right-0.5 w-3 h-3 rounded-full bg-[#B4691E] ring-2 ring-white">
                </span>
              </div>
              <div class="hidden md:block leading-tight">
                <div class="text-xs font-semibold">{@user_name}</div>
                <div class="text-[11px] opacity-60">Client account</div>
              </div>
            </div>
          </div>

          <%!-- Center Brand Title --%>
          <button
            phx-click="back_to_home"
            class={[
              "items-center justify-self-center gap-2.5 cursor-pointer",
              if(@selected_property, do: "hidden md:flex", else: "flex")
            ]}
          >
            <span class={[
              "w-8 h-8 rounded-lg flex items-center justify-center shadow-sm",
              if(@theme == :dark,
                do: "bg-[#B8D4F5] text-[#0B121E]",
                else: "bg-[#092136] text-white"
              )
            ]}>
              <svg class="w-4 h-4" fill="currentColor" viewBox="0 0 20 20">
                <path d="M10.707 2.293a1 1 0 00-1.414 0l-7 7a1 1 0 001.414 1.414L4 10.414V17a1 1 0 001 1h2a1 1 0 001-1v-2a1 1 0 011-1h2a1 1 0 011 1v2a1 1 0 001 1h2a1 1 0 001-1v-6.586l.293.293a1 1 0 001.414-1.414l-7-7z" />
              </svg>
            </span>
            <span class="font-serif font-bold text-xl tracking-tight">Home</span>
          </button>

          <%!-- Right: Location and navigation --%>
            <div class="flex min-w-0 items-center justify-self-end gap-4">
            <nav class="hidden md:flex items-center gap-1.5 text-xs font-medium">
              <button
                phx-click="set_tab"
                phx-value-tab="home"
                class={[
                  "px-3 py-1.5 rounded-lg flex items-center gap-1.5 transition",
                  if(@active_tab == :home,
                    do: if(@theme == :dark, do: "bg-[#1E293B] text-white font-semibold", else: "bg-[#F5EFE6] text-[#092136] font-semibold"),
                    else: "opacity-75 hover:opacity-100"
                  )
                ]}
              >
                <.icon name="hero-home" class="w-3.5 h-3.5" />
                Home
              </button>
              <button
                phx-click="set_tab"
                phx-value-tab="saved"
                class={[
                  "px-3 py-1.5 rounded-lg flex items-center gap-1.5 transition",
                  if(@active_tab == :saved,
                    do: if(@theme == :dark, do: "bg-[#1E293B] text-white font-semibold", else: "bg-[#F5EFE6] text-[#092136] font-semibold"),
                    else: "opacity-75 hover:opacity-100"
                  )
                ]}
              >
                <.icon name="hero-bookmark" class="w-3.5 h-3.5" />
                Saved
              </button>
              <.link
                navigate={~p"/settings"}
                class="px-3 py-1.5 rounded-lg flex items-center gap-1.5 opacity-75 hover:opacity-100 transition"
              >
                <.icon name="hero-cog-6-tooth" class="w-3.5 h-3.5" />
                Settings
              </.link>
            </nav>

            <div :if={@user_location_status == :available and is_nil(@selected_property)} class="hidden md:block max-w-48 truncate">
              <span
                class={[
                  "inline-flex items-center gap-1.5 rounded-full border px-2.5 py-1 font-mono text-[10px]",
                  if(@theme == :dark,
                    do: "bg-[#162032] border-[#26354D] text-slate-300",
                    else: "bg-[#F5EFE6] border-[#E6DDD0] text-slate-600"
                  )
                ]}
                title="Your current location"
              >
                <.icon name="hero-map-pin" class="w-3 h-3 shrink-0" />
                <span class="truncate">{@user_location_label}</span>
              </span>
            </div>
          </div>
        </div>
      </header>

      <%!-- MAIN CONTENT AREA --%>
      <main class="max-w-6xl mx-auto px-4 sm:px-6 pt-5 space-y-6">
        <%= cond do %>
          <% @selected_property != nil -> %>
            <.property_detail_view
              property={@selected_property}
              selected_property_image_index={@selected_property_image_index}
              unit_filter={@unit_filter}
              booked_unit_ids={@booked_unit_ids}
              property_type={@property_type}
              theme={@theme}
            />
          <% @active_tab == :saved -> %>
            <.saved_properties_view
              properties={@saved_properties}
              saved_property_ids={@saved_property_ids}
              theme={@theme}
            />
          <% @active_tab == :booked -> %>
            <.booked_units_view properties={@properties} booked_unit_ids={@booked_unit_ids} theme={@theme} />
          <% @active_tab == :inquiries -> %>
            <.inquiries_view theme={@theme} />
          <% true -> %>
            <%!-- 1. WELCOME BANNER CARD --%>
            <section class={[
              "rounded-2xl border p-5 sm:px-7 sm:py-6 transition-colors",
              if(@theme == :dark,
                do: "bg-[#111B2B] border-[#1F2E45]",
                else: "bg-white border-[#E6DDD0] shadow-[0_1px_3px_rgba(15,30,46,0.04)]"
              )
            ]}>
              <div class="flex items-center justify-between gap-4">
                <div>
                  <h1 class="font-serif font-bold text-2xl sm:text-[28px] tracking-tight">
                    {@greeting}, {@user_name}
                  </h1>
                  <p class="text-xs sm:text-sm opacity-70 mt-1">
                    <%= if @theme == :dark do %>
                      <span class="md:hidden">Browse available properties and save your favorites</span>
                      <span class="hidden md:inline">
                        Browse current listings, inspect available units, or save properties to compare.
                      </span>
                    <% else %>
                      <span class="md:hidden">Browse available properties and save your favorites</span>
                      <span class="hidden md:inline">
                        Browse current listings, inspect available units, or save properties to compare.
                      </span>
                    <% end %>
                  </p>
                </div>

                <button
                  phx-click="toggle_search"
                  aria-label="Search properties"
                  class={[
                    "w-11 h-11 rounded-full flex items-center justify-center border shrink-0 transition",
                    if(@theme == :dark,
                      do: "bg-[#182438] border-[#2A3B56] text-slate-200 hover:bg-[#1F2E45]",
                      else: "bg-[#FAF6F0] border-[#E6DDD0] text-[#0F1E2E] hover:bg-[#F2EAE0]"
                    )
                  ]}
                >
                  <svg
                    class="w-4 h-4"
                    fill="none"
                    stroke="currentColor"
                    stroke-width="2"
                    viewBox="0 0 24 24"
                  >
                    <path
                      stroke-linecap="round"
                      stroke-linejoin="round"
                      d="M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z"
                    />
                  </svg>
                </button>
              </div>

              <%= if @search_open do %>
                <form phx-change="search" class="mt-4">
                  <input
                    type="text"
                    name="query"
                    value={@search_query}
                    placeholder="Filter by property name or street..."
                    autofocus
                    class={[
                      "w-full rounded-xl px-4 py-2.5 text-sm border focus:outline-none",
                      if(@theme == :dark,
                        do: "bg-[#0B121E] border-[#2A3B56] text-white placeholder-slate-500",
                        else: "bg-[#FAF6F0] border-[#DCD1C0] text-[#0F1E2E] placeholder-slate-400"
                      )
                    ]}
                  />
                </form>
              <% end %>
            </section>

            <%!-- 2. LIVE LOCATION & MOVE-IN MAP CARD --%>
            <section class={[
              "rounded-2xl border overflow-hidden transition-colors",
              if(@theme == :dark,
                do: "bg-[#131E30] border-[#1F2E45]",
                else: "bg-[#F7EFE4] border-[#E6DDD0] shadow-[0_1px_3px_rgba(15,30,46,0.04)]"
              )
            ]}>
              <%!-- Card Header --%>
              <div class="px-4 sm:px-5 py-3.5 flex items-center justify-between gap-2">
                <div class="flex items-center gap-2.5 flex-wrap">
                  <span class={[
                    "flex items-center gap-2 font-semibold text-sm",
                    if(@theme == :dark, do: "text-slate-100", else: "text-[#0F1E2E]")
                  ]}>
                    <svg
                      class={[
                        "w-4 h-4",
                        if(@theme == :dark, do: "text-[#7CC4FA]", else: "text-[#0F1E2E]")
                      ]}
                      fill="none"
                      stroke="currentColor"
                      stroke-width="2"
                      viewBox="0 0 24 24"
                    >
                      <circle cx="12" cy="12" r="7" />
                      <circle cx="12" cy="12" r="2" />
                      <path d="M12 2v3M12 19v3M2 12h3M19 12h3" />
                    </svg>
                    <span class="md:hidden">Live Location</span>
                    <span class="hidden md:inline">Live Location & Move-In Map</span>
                  </span>

                  <%!-- Desktop Status Pill --%>
                  <span class={[
                    "hidden md:inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-xs font-medium border",
                    if(@theme == :dark,
                      do: "bg-[#0F172A] border-[#26354D] text-slate-200",
                      else: "bg-white border-[#E6DDD0] text-[#0F1E2E]"
                    )
                  ]}>
                    <span class="w-2 h-2 rounded-full bg-emerald-500 animate-pulse"></span>
                    Moving to Harborview Mews · Unit 2B
                  </span>
                </div>

                <%!-- Action Buttons --%>
                <div class="flex items-center gap-2">
                  <button
                    phx-click="toggle_map_expand"
                    class={[
                      "px-2.5 py-1.5 rounded-lg border text-xs font-medium flex items-center gap-1.5 transition",
                      if(@theme == :dark,
                        do: "bg-[#19263C] border-[#2C3E5C] text-slate-200 hover:bg-[#22324E]",
                        else: "bg-white border-[#E2D8C8] text-[#0F1E2E] hover:bg-[#FAF6F0]"
                      )
                    ]}
                  >
                    <svg
                      class="w-3.5 h-3.5"
                      fill="none"
                      stroke="currentColor"
                      stroke-width="2"
                      viewBox="0 0 24 24"
                    >
                      <path
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        d="M4 8V4m0 0h4M4 4l5 5m11-1V4m0 0h-4m4 0l-5 5M4 16v4m0 0h4m-4 0l5-5m11 5l-5-5m5 5v-4m0 4h-4"
                      />
                    </svg>
                    <span class="hidden md:inline">
                      {if @map_expanded, do: "Collapse Map", else: "Expand Map"}
                    </span>
                  </button>

                  <button
                    phx-click="toggle_map_mode"
                    class={[
                      "px-3 py-1.5 rounded-lg text-xs font-semibold flex items-center gap-1.5 transition",
                      if(@theme == :dark,
                        do: "bg-[#B8D4F5] text-[#0B121E] hover:bg-[#CBE0F8]",
                        else: "bg-[#092136] text-white hover:bg-[#103250]"
                      )
                    ]}
                  >
                    <svg
                      class="w-3.5 h-3.5"
                      fill="none"
                      stroke="currentColor"
                      stroke-width="2"
                      viewBox="0 0 24 24"
                    >
                      <path
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        d="M8 7h12m0 0l-4-4m4 4l-4 4m0 6H4m0 0l4 4m-4-4l4-4"
                      />
                    </svg>
                    <span class="md:hidden">{if @map_mode == :map, do: "Balance", else: "Map"}</span>
                    <span class="hidden md:inline">
                      {if @map_mode == :map, do: "Flip to Balance", else: "Flip to Map"}
                    </span>
                  </button>
                </div>
              </div>

              <%= if @map_mode == :map do %>
                <%!-- Map Canvas --%>
                <div
                  style={
                    if(@theme == :dark,
                      do:
                        "background-image: linear-gradient(to right, rgba(148,163,184,0.08) 1px, transparent 1px), linear-gradient(to bottom, rgba(148,163,184,0.08) 1px, transparent 1px); background-size: 72px 44px;",
                      else:
                        "background-image: linear-gradient(to right, rgba(15,30,46,0.08) 1px, transparent 1px), linear-gradient(to bottom, rgba(15,30,46,0.08) 1px, transparent 1px); background-size: 88px 46px;"
                    )
                  }
                  class={[
                    "relative px-4 sm:px-5 py-3.5 flex flex-col justify-between transition-all duration-300",
                    if(@map_expanded, do: "h-72 sm:h-80", else: "h-48 sm:h-52"),
                    if(@theme == :dark, do: "bg-[#0D1624]", else: "bg-[#DDE2E7]")
                  ]}
                >
                  <%!-- Top Overlay Row --%>
                  <div class="flex items-center justify-between gap-2 z-10">
                    <%!-- Mobile Moving Pill --%>
                    <span class={[
                      "md:hidden inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-xs font-medium border",
                      if(@theme == :dark,
                        do: "bg-[#111B2B]/90 border-[#26354D] text-slate-200",
                        else: "bg-white/95 border-[#E2D8C8] text-[#0F1E2E]"
                      )
                    ]}>
                      <span class="w-2 h-2 rounded-full bg-emerald-500"></span>
                      Moving to Unit 2B · 12 min
                    </span>

                    <%!-- Mobile Light Active Move Tag --%>
                    <%= if @theme == :light do %>
                      <span class="md:hidden px-2.5 py-1 rounded-lg bg-white/95 border border-[#E2D8C8] text-[11px] font-medium text-[#0F1E2E]">
                        Active Move
                      </span>
                    <% end %>

                    <%!-- Desktop Origin & Destination Pins --%>
                    <span class={[
                      "hidden md:inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-medium border shadow-sm",
                      if(@theme == :dark,
                        do: "bg-[#111B2B] border-[#26354D] text-slate-200",
                        else: "bg-white border-[#E2D8C8] text-[#0F1E2E]"
                      )
                    ]}>
                      <span class="text-amber-600">📍</span>
                      Henry's Current Location · Cabrillo Waterfront
                    </span>

                    <span class={[
                      "hidden md:inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-lg text-xs font-semibold shadow-sm",
                      if(@theme == :dark,
                        do: "bg-[#B8D4F5] text-[#0B121E]",
                        else: "bg-[#092136] text-white"
                      )
                    ]}>
                      <span>📍</span> Harborview Mews · 0.4 mi (12 min)
                    </span>
                  </div>

                  <%!-- Curved Route Arc SVG --%>
                  <svg
                    viewBox="0 0 400 100"
                    preserveAspectRatio="none"
                    class="absolute inset-0 w-full h-full pointer-events-none"
                  >
                    <path
                      d="M 110 82 Q 200 42 275 32"
                      fill="none"
                      stroke={if(@theme == :dark, do: "#64748B", else: "#788591")}
                      stroke-width="2.2"
                      stroke-linecap="round"
                    />
                  </svg>

                  <%!-- Bottom Overlay Row --%>
                  <div class="flex items-center justify-between gap-2 z-10">
                    <%!-- Mobile Origin / Destination Pills --%>
                    <span class={[
                      "md:hidden inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-medium border",
                      if(@theme == :dark,
                        do: "bg-[#111B2B] border-[#26354D] text-slate-200",
                        else: "bg-white border-[#E2D8C8] text-[#0F1E2E]"
                      )
                    ]}>
                      <span class="text-amber-600">📍</span> Henry · Cabrillo Blvd
                    </span>

                    <span class={[
                      "md:hidden inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-semibold",
                      if(@theme == :dark,
                        do: "bg-[#B8D4F5] text-[#0B121E]",
                        else: "bg-[#092136] text-white"
                      )
                    ]}>
                      <span>📍</span> Harborview Mews
                    </span>

                    <%!-- Desktop Keyless Entry & Coordinates --%>
                    <span class={[
                      "hidden md:inline-flex items-center gap-2 px-3 py-1.5 rounded-lg text-xs font-medium border shadow-sm",
                      if(@theme == :dark,
                        do: "bg-[#111B2B] border-[#26354D] text-slate-200",
                        else: "bg-white border-[#E2D8C8] text-[#0F1E2E]"
                      )
                    ]}>
                      <span>🚚</span> Move-in window active · Keyless entry ready at 2:00 PM
                    </span>

                    <span class={[
                      "hidden md:inline-flex items-center px-3 py-1.5 rounded-lg font-mono text-[11px] border shadow-sm",
                      if(@theme == :dark,
                        do: "bg-[#111B2B] border-[#26354D] text-slate-300",
                        else: "bg-white border-[#E2D8C8] text-[#0F1E2E]"
                      )
                    ]}>
                      34.4133° N, 119.6850° W
                    </span>
                  </div>
                </div>

                <%!-- Mobile Light Bottom GPS Footer Bar --%>
                <%= if @theme == :light do %>
                  <div class="md:hidden bg-white px-4 py-2.5 border-t border-[#E6DDD0] flex items-center justify-between text-xs">
                    <span class="opacity-75">3 properties within 1.5 mi</span>
                    <span class="font-mono font-semibold text-[#0F1E2E]">GPS Active</span>
                  </div>
                <% end %>
              <% else %>
                <%!-- Flipped Balance & Escrow Summary View --%>
                <div class={[
                  "p-5 sm:p-6 grid grid-cols-1 sm:grid-cols-3 gap-4 border-t",
                  if(@theme == :dark,
                    do: "bg-[#0D1624] border-[#1F2E45]",
                    else: "bg-white border-[#E6DDD0]"
                  )
                ]}>
                  <div>
                    <div class="text-xs opacity-65">Move-In Deposit & First Month</div>
                    <div class="font-serif font-bold text-2xl mt-1">$3,700.00</div>
                    <div class="text-xs text-emerald-500 font-medium mt-0.5">
                      Paid in full · Escrow verified
                    </div>
                  </div>
                  <div>
                    <div class="text-xs opacity-65">Active Lease Unit</div>
                    <div class="font-semibold text-base mt-1">Harborview Mews · Unit 2B</div>
                    <div class="text-xs opacity-70 mt-0.5">$1,850/mo · Auto-pay enabled</div>
                  </div>
                  <div>
                    <div class="text-xs opacity-65">Digital Key PIN</div>
                    <div class="font-mono font-bold text-xl mt-1 tracking-widest">#4829</div>
                    <div class="text-xs opacity-70 mt-0.5">Activates today at 2:00 PM</div>
                  </div>
                </div>
              <% end %>
            </section>

            <%!-- Property type tabs --%>
            <nav class="flex items-center gap-2 overflow-x-auto pb-1" aria-label="Property type">
              <%= for {type, label} <- [{:all, "All"}, {:airbnb, "Airbnb"}, {:rent, "Rentals"}, {:buy, "Buy"}] do %>
                <button type="button" phx-click="filter_property_type" phx-value-type={type} class={["shrink-0 rounded-full border px-4 py-2 text-xs font-medium transition", if(@property_type == type, do: "bg-[#092136] text-white border-[#092136]", else: "border-current/15 opacity-70 hover:opacity-100")]}>
                  {label}
                </button>
              <% end %>
            </nav>

            <%!-- 3. PROPERTIES GRID SECTION --%>
            <section class="space-y-3.5">
              <div class="flex items-baseline justify-between">
                <h2 class="font-serif font-bold text-xl tracking-tight">
                  <span class="md:hidden">Properties</span>
                  <span class="hidden md:inline">Available Properties</span>
                </h2>
                <span class="text-xs opacity-65">
                  <span class="md:hidden">
                    {if @theme == :light, do: "Tap a property to view units"}
                  </span>
                  <span class="hidden md:inline">
                    Select any property to inspect available & unavailable units
                  </span>
                </span>
              </div>

              <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
                <%= for {property, idx} <- Enum.with_index(@filtered_properties) do %>
                  <article
                    phx-click="select_property"
                    phx-value-id={property.id}
                    class={[
                      "group rounded-2xl border overflow-hidden cursor-pointer transition-all duration-200 hover:-translate-y-0.5",
                      if(idx == 3, do: "hidden md:block", else: "block"),
                      if(@theme == :dark,
                        do: "bg-[#111B2B] border-[#1F2E45] hover:border-[#3A5278]",
                        else:
                          "bg-white border-[#E6DDD0] hover:border-[#C8B9A3] shadow-[0_1px_3px_rgba(15,30,46,0.04)]"
                      )
                    ]}
                  >
                    <div class="aspect-[16/10] overflow-x-auto overflow-y-hidden bg-slate-800 snap-x snap-mandatory flex">
                      <img :for={image <- property.images} src={image} alt={property.name} class="h-full min-w-full snap-center object-cover group-hover:scale-105 transition-transform duration-300" />
                    </div>

                    <div class="p-4">
                      <%!-- Mobile Card Metadata Layout --%>
                      <div class="md:hidden">
                        <div class="flex items-center justify-between gap-2">
                          <h3 class="font-serif font-bold text-base">{property.name}</h3>
                          <span class={[
                            "text-xs font-semibold",
                            "text-emerald-500"
                          ]}>
                            {property.open_units} {if property.open_units == 1,
                              do: "unit",
                              else: "units"} open
                          </span>
                        </div>
                        <p class="text-xs opacity-70 mt-1">
                          {property.address} · {property.distance} · From {property.min_price}
                        </p>
                        <div class="mt-2 flex flex-wrap gap-1.5">
                          <span :for={purpose <- property.purposes} class="rounded-full bg-emerald-500/10 px-2 py-0.5 text-[10px] font-semibold text-emerald-600">{purpose}</span>
                        </div>
                      </div>

                      <%!-- Desktop Card Metadata Layout --%>
                      <div class="hidden md:block">
                        <h3 class="font-serif font-bold text-base">{property.name}</h3>
                        <p class="text-xs opacity-70 mt-0.5">
                          {property.address} · {property.distance}
                        </p>
                        <div class="flex items-center justify-between mt-3 pt-2.5 border-t border-current/10">
                          <span class={[
                            "text-xs font-semibold",
                            "text-emerald-500"
                          ]}>
                            {property.open_units} {if property.open_units == 1,
                              do: "unit",
                              else: "units"} open
                          </span>
                          <span class="font-mono text-xs font-semibold">
                            {property.min_price}
                          </span>
                        </div>
                        <div class="mt-2 flex flex-wrap gap-1.5">
                          <span :for={purpose <- property.purposes} class="rounded-full bg-emerald-500/10 px-2 py-0.5 text-[10px] font-semibold text-emerald-600">{purpose}</span>
                        </div>
                      </div>
                    </div>
                  </article>
                <% end %>
              </div>
            </section>
        <% end %>
      </main>

      <%!-- MOBILE BOTTOM TAB BAR --%>
      <nav class={[
        "property-bottom-nav md:hidden fixed left-1/2 bottom-4 z-80 flex -translate-x-1/2 items-center justify-evenly rounded-3xl shadow-2xl bottom-nav-glass w-[min(94vw,28rem)] px-2 py-2",
        if(@theme == :dark,
          do: "bg-[#0F172A] border-[#1E293B] text-slate-300",
          else: "bg-white border-[#E6DDD0] text-[#0F1E2E]"
        )
      ]}>
        <button
          phx-click="set_tab"
          phx-value-tab="home"
          class="bottom-nav-item flex flex-1 flex-col items-center justify-center gap-0.5 text-[9px] font-medium transition focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-500"
          style="color: var(--color-text)"
        >
          <svg class="w-5 h-5" fill="currentColor" viewBox="0 0 20 20">
            <path d="M10.707 2.293a1 1 0 00-1.414 0l-7 7a1 1 0 001.414 1.414L4 10.414V17a1 1 0 001 1h2a1 1 0 001-1v-2a1 1 0 011-1h2a1 1 0 011 1v2a1 1 0 001 1h2a1 1 0 001-1v-6.586l.293.293a1 1 0 001.414-1.414l-7-7z" />
          </svg>
          <span class="tracking-wide">HOME</span>
        </button>

        <button
          phx-click="set_tab"
          phx-value-tab="saved"
          class="bottom-nav-item flex flex-1 flex-col items-center justify-center gap-0.5 text-[9px] font-medium transition focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-500"
          style="color: var(--color-text)"
        >
          <svg class="w-5 h-5" fill="none" viewBox="0 0 24 24" stroke-width="1.5" stroke="currentColor"><path stroke-linecap="round" stroke-linejoin="round" d="M17.593 3.322c1.1.128 1.907 1.077 1.907 2.185V21L12 17.25 4.5 21V5.507c0-1.108.806-2.057 1.907-2.185a48.507 48.507 0 0 1 11.186 0Z" /></svg>
          <span class="tracking-wide">SAVED</span>
        </button>

        <button phx-click="set_tab" phx-value-tab="inquiries" class="bottom-nav-item flex flex-1 flex-col items-center justify-center gap-0.5 text-[9px] font-medium transition focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-500" style="color: var(--color-text)" aria-label="Inquiries">
          <svg class="h-5 w-5" fill="none" stroke="currentColor" stroke-width="1.5" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M8 10h.01M12 10h.01M16 10h.01M9 16H5a2 2 0 01-2-2V6a2 2 0 012-2h14a2 2 0 012 2v8a2 2 0 01-2 2h-5l-5 5v-5z" /></svg>
          <span class="tracking-wide">INQUIRIES</span>
        </button>

        <button
          navigate={~p"/settings"}
          class="bottom-nav-item flex flex-1 flex-col items-center justify-center gap-0.5 text-[9px] font-medium transition focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-500"
          style="color: var(--color-text)"
        >
          <svg
            class="w-5 h-5"
            fill="none"
            stroke="currentColor"
            stroke-width="1.8"
            viewBox="0 0 24 24"
          >
            <path
              stroke-linecap="round"
              stroke-linejoin="round"
              d="M10.325 4.317c.426-1.756 2.924-1.756 3.35 0a1.724 1.724 0 002.573 1.066c1.543-.94 3.31.826 2.37 2.37a1.724 1.724 0 001.065 2.572c1.756.426 1.756 2.924 0 3.35a1.724 1.724 0 00-1.066 2.573c.94 1.543-.826 3.31-2.37 2.37a1.724 1.724 0 00-2.572 1.065c-.426 1.756-2.924 1.756-3.35 0a1.724 1.724 0 00-2.573-1.066c-1.543.94-3.31-.826-2.37-2.37a1.724 1.724 0 00-1.065-2.572c-1.756-.426-1.756-2.924 0-3.35a1.724 1.724 0 001.066-2.573c-.94-1.543.826-3.31 2.37-2.37.996.608 2.296.07 2.572-1.065z"
            />
            <path stroke-linecap="round" stroke-linejoin="round" d="M15 12a3 3 0 11-6 0 3 3 0 016 0z" />
          </svg>
          <span class="tracking-wide">SETTINGS</span>
        </button>
      </nav>
    </div>
    """
  end

  # ============================================================================
  # PROPERTY & UNIT BOOKING COMPONENT (MOBILE & DESKTOP)
  # ============================================================================
  defp property_detail_view(assigns) do
    type_units =
      if assigns.property_type == :all do
        assigns.property.units
      else
        Enum.filter(assigns.property.units, &(String.downcase(to_string(&1.purpose)) == to_string(assigns.property_type)))
      end

    available_count = Enum.count(type_units, &(&1.status in [:available, "available", "vacant"]))
    unavailable_count = Enum.count(type_units, &(&1.status in [:unavailable, "unavailable", "leased", "occupied"]))

    filtered_units =
      case assigns.unit_filter do
        :available -> Enum.filter(type_units, &(&1.status in [:available, "available", "vacant"]))
        :unavailable -> Enum.filter(type_units, &(&1.status in [:unavailable, "unavailable", "leased", "occupied"]))
        :all -> type_units
      end

    assigns =
      assigns
      |> assign(:available_count, available_count)
      |> assign(:unavailable_count, unavailable_count)
      |> assign(:filtered_units, filtered_units)
      |> assign(:type_units, type_units)

    ~H"""
    <div class="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
      <%!-- LEFT COLUMN: PROPERTY SUMMARY CARD --%>
      <aside class={[
        "lg:col-span-5 rounded-2xl border overflow-hidden",
        if(@theme == :dark,
          do: "bg-[#111B2B] border-[#1F2E45]",
          else: "bg-white border-[#E6DDD0] shadow-[0_1px_3px_rgba(15,30,46,0.04)]"
        )
      ]}>
        <div
          id="property-photo-gallery"
          phx-hook="PropertyPhotoGallery"
          data-house-id={@property.id}
          data-like-enabled="false"
          data-selected-index={@selected_property_image_index}
          data-photo-count={length(@property.images)}
          class="aspect-[16/10] flex snap-x snap-mandatory overflow-x-auto overflow-y-hidden overscroll-x-contain bg-slate-800 touch-pan-x"
          style="scrollbar-width: none; scroll-behavior: smooth;"
        >
          <img
            :for={image <- @property.images}
            src={image}
            alt={@property.name}
            class="h-full w-full shrink-0 snap-center object-cover"
          />
        </div>
        <div
          :if={length(@property.images) > 1}
          id="property-photo-chooser"
          role="group"
          aria-label="Choose a property photo"
          class="flex gap-1.5 overflow-x-auto overscroll-x-contain px-3 pt-2 pb-1 touch-pan-x"
        >
          <button
            :for={{image, index} <- Enum.with_index(@property.images)}
            id={"select-property-photo-#{@property.id}-#{index}"}
            type="button"
            phx-click="select_property_photo"
            phx-value-house_id={@property.id}
            phx-value-index={index}
            aria-label={"Show property photo #{index + 1}"}
            aria-pressed={index == @selected_property_image_index}
            class={[
              "h-10 w-14 shrink-0 overflow-hidden rounded-lg border-2 transition hover:opacity-100",
              if(index == @selected_property_image_index,
                do: "border-emerald-500 opacity-100",
                else: "border-current/20 opacity-60"
              )
            ]}
          >
            <img src={image} alt="" class="h-full w-full object-cover" loading="lazy" />
          </button>
        </div>

        <%!-- Mobile Summary Footer --%>
        <div class="p-4 flex items-center justify-between gap-3 lg:hidden">
          <p class="text-xs opacity-80 leading-relaxed">
            {@property.description}
          </p>
          <span class="shrink-0 px-2.5 py-1 rounded-md bg-[#15803D] text-white text-xs font-semibold">
            {@available_count} Open
          </span>
        </div>

        <%!-- Desktop Summary Body --%>
        <div class="hidden lg:block p-6">
          <div class="flex items-center justify-between gap-2">
            <h1 class="font-serif font-bold text-2xl">{@property.name}</h1>
            <span class="px-2.5 py-1 rounded-md bg-[#15803D] text-white text-xs font-semibold">
              {@available_count} Open
            </span>
          </div>

          <p class="text-sm opacity-75 mt-2">
            {@property.address}, {@property.city} · {@property.distance} from your current location.
          </p>

          <div class="mt-5 pt-4 border-t border-current/10 grid grid-cols-2 gap-4 text-xs">
            <div>
              <div class="opacity-65">Total Units</div>
              <div class="font-semibold text-sm mt-0.5">
                {@property.total_units} Units ({@available_count} Open, {@unavailable_count} Unavailable)
              </div>
            </div>
            <div>
              <div class="opacity-65">Move-In Access</div>
              <div class="font-mono font-semibold text-sm mt-0.5">
                {@property.move_in_access}
              </div>
            </div>
          </div>

          <button
            phx-click="back_to_home"
            class="mt-6 text-xs font-semibold opacity-70 hover:opacity-100 flex items-center gap-1.5"
          >
            ← Back to all properties
          </button>
        </div>
      </aside>

      <%!-- RIGHT COLUMN: UNITS LIST & FILTER TABS --%>
      <div class="lg:col-span-7 space-y-4">
        <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <h2 class="hidden lg:block font-serif font-bold text-xl">
            Units in this Property
          </h2>

          <%!-- Filter Segmented Control --%>
          <div class={[
            "grid grid-cols-3 sm:inline-flex p-1 rounded-xl border text-xs font-medium",
            if(@theme == :dark,
              do: "bg-[#111B2B] border-[#1F2E45]",
              else: "bg-[#F5EFE6] border-[#E6DDD0]"
            )
          ]}>
            <button
              phx-click="filter_units"
              phx-value-filter="all"
              class={[
                "px-3.5 py-1.5 rounded-lg transition",
                if(@unit_filter == :all,
                  do:
                    if(@theme == :dark,
                      do: "bg-[#1E293B] text-white font-semibold shadow-sm",
                      else: "bg-white text-[#0F1E2E] font-semibold shadow-sm"
                    ),
                  else: "opacity-75 hover:opacity-100"
                )
              ]}
            >
              All ({length(@type_units)})
            </button>

            <button
              phx-click="filter_units"
              phx-value-filter="available"
              class={[
                "px-3.5 py-1.5 rounded-lg transition",
                if(@unit_filter == :available,
                  do:
                    if(@theme == :dark,
                      do: "bg-[#1E293B] text-white font-semibold shadow-sm",
                      else: "bg-white text-[#0F1E2E] font-semibold shadow-sm"
                    ),
                  else: "opacity-75 hover:opacity-100"
                )
              ]}
            >
              Available ({@available_count})
            </button>

            <button
              phx-click="filter_units"
              phx-value-filter="unavailable"
              class={[
                "px-3.5 py-1.5 rounded-lg transition",
                if(@unit_filter == :unavailable,
                  do:
                    if(@theme == :dark,
                      do: "bg-[#1E293B] text-white font-semibold shadow-sm",
                      else: "bg-white text-[#0F1E2E] font-semibold shadow-sm"
                    ),
                  else: "opacity-75 hover:opacity-100"
                )
              ]}
            >
              Unavailable ({@unavailable_count})
            </button>
          </div>
        </div>

        <%!-- UNIT CARDS --%>
        <div class="space-y-3.5">
          <%= for unit <- @filtered_units do %>
            <% is_available = unit.status == :available %>
            <% is_booked = Enum.any?(@booked_unit_ids, &(to_string(&1) == to_string(unit.id))) %>

            <div class={[
              "rounded-2xl border overflow-hidden transition",
              if(is_available,
                do:
                  if(@theme == :dark,
                    do: "bg-[#111B2B] border-[#1F2E45]",
                    else: "bg-white border-[#E6DDD0] shadow-[0_1px_3px_rgba(15,30,46,0.04)]"
                  ),
                else:
                  if(@theme == :dark,
                    do: "bg-[#0E1624] border-[#1B2638] opacity-80",
                    else: "bg-[#F8F3EC] border-[#E6DDD0]"
                  )
              )
            ]}>
              <%!-- Mobile Vertical Unit Card --%>
              <div class="lg:hidden">
                <div class="relative aspect-[16/10] bg-slate-800">
                  <img src={unit.image} alt={unit.title} class="w-full h-full object-cover" />
                  <span class="absolute bottom-2.5 right-2.5 px-2.5 py-1 rounded-md bg-black/65 text-white text-[11px] font-medium backdrop-blur-sm">
                    {unit.photos_count} photos
                  </span>
                </div>

                <div class="p-4">
                  <div class="flex items-start justify-between gap-2">
                    <div class="min-w-0">
                      <div class="flex flex-wrap items-baseline gap-x-2 gap-y-1">
                      <h3 class="font-serif font-bold text-base">{unit.title}</h3>
                      <span class="font-mono font-bold text-sm text-emerald-700">{unit.price}</span>
                      </div>
                      <p class="mt-1 text-xs font-medium text-sky-700">{unit.purpose}</p>
                      <%= if is_available do %>
                        <span class="inline-block mt-1 px-2 py-0.5 rounded bg-[#15803D] text-white text-[11px] font-semibold">
                          Available
                        </span>
                      <% else %>
                        <span class="inline-block mt-1 px-2 py-0.5 rounded bg-[#EAE2D6] text-[#6E6559] text-[11px] font-semibold">
                          Unavailable
                        </span>
                      <% end %>
                    </div>
                  </div>

                  <div class="mt-2 space-y-1 text-xs opacity-75">
                    <p>{unit.specs}</p>
                    <p :if={unit.mobile_sub != ""}>{unit.mobile_sub}</p>
                    <p>{unit.price_detail}</p>
                    <p :if={unit.features != []}>Features: {Enum.join(unit.features, " · ")}</p>
                  </div>

                  <%= if is_available do %>
                    <div class="mt-4 pt-3 border-t border-current/10 flex items-center justify-between">
                      <span class="text-xs opacity-75">{unit.availability_text}</span>
                      <button
                        phx-click="book_unit"
                        phx-value-id={unit.id}
                        class={[
                          "px-4 py-2 rounded-lg text-xs font-semibold transition",
                          if(is_booked,
                            do: "bg-emerald-700 text-white",
                            else:
                              if(@theme == :dark,
                                do: "bg-[#B8D4F5] text-[#0B121E]",
                                else: "bg-[#092136] text-white"
                              )
                          )
                        ]}
                      >
                        {if is_booked, do: "Booked ✓", else: "Book Unit"}
                      </button>
                    </div>
                  <% end %>
                </div>
              </div>

              <%!-- Desktop Horizontal Unit Row --%>
              <div class="hidden lg:flex items-center justify-between gap-4 p-4">
                <div class="flex items-center gap-4 min-w-0">
                  <div class="relative w-24 h-16 rounded-xl overflow-hidden shrink-0 bg-slate-800">
                    <img src={unit.image} alt={unit.title} class="w-full h-full object-cover" />
                    <span class="absolute bottom-1 right-1 px-1.5 py-0.5 rounded bg-black/70 text-white text-[10px] font-semibold">
                      {unit.photos_count}
                    </span>
                  </div>

                  <div class="min-w-0">
                    <div class="flex items-center gap-2">
                      <h3 class="font-serif font-bold text-base truncate">{unit.title}</h3>
                      <span class="font-mono font-bold text-sm text-emerald-700 shrink-0">{unit.price}</span>
                      <%= if is_available do %>
                        <span class="px-2 py-0.5 rounded bg-[#15803D] text-white text-[11px] font-semibold shrink-0">
                          Available
                        </span>
                      <% else %>
                        <span class="px-2 py-0.5 rounded bg-[#EAE2D6] text-[#6E6559] text-[11px] font-semibold shrink-0">
                          Unavailable
                        </span>
                      <% end %>
                    </div>
                    <p class="text-xs opacity-75 mt-1 truncate">{unit.specs} · {unit.desktop_sub}</p>
                    <p class="text-xs opacity-75 mt-1">{unit.price_detail}<span :if={unit.features != []}> · {Enum.join(unit.features, " · ")}</span></p>
                  </div>
                </div>

                <div class="flex items-center gap-4 shrink-0">
                  <%= if is_available do %>
                    <button
                      phx-click="book_unit"
                      phx-value-id={unit.id}
                      class={[
                        "px-4 py-2 rounded-lg text-xs font-semibold transition",
                        if(is_booked,
                          do: "bg-emerald-700 text-white",
                          else:
                            if(@theme == :dark,
                              do: "bg-[#B8D4F5] text-[#0B121E] hover:bg-[#CBE0F8]",
                              else: "bg-[#092136] text-white hover:bg-[#103250]"
                            )
                        )
                      ]}
                    >
                      {if is_booked, do: "Booked ✓", else: "Book Unit"}
                    </button>
                  <% else %>
                    <button
                      disabled
                      class="px-4 py-2 rounded-lg text-xs font-semibold bg-[#F2EAE0] text-[#7D7366] border border-[#E2D8C8] cursor-not-allowed"
                    >
                      Unavailable
                    </button>
                  <% end %>
                </div>
              </div>
            </div>
          <% end %>
          <p :if={@filtered_units == []} class="rounded-xl border border-current/10 p-5 text-sm opacity-70">
            No units match these filters.
          </p>
        </div>
      </div>
    </div>
    """
  end

  # ============================================================================
  # BOOKED UNITS & INQUIRIES TAB VIEWS
  # ============================================================================
  defp booked_units_view(assigns) do
    booked_items =
      for property <- assigns.properties,
          unit <- property.units,
          unit.id in assigns.booked_unit_ids do
        {property, unit}
      end

    assigns = assign(assigns, :booked_items, booked_items)

    ~H"""
    <section class="space-y-4">
      <div class="flex items-center justify-between">
        <h1 class="font-serif font-bold text-2xl">Booked Units</h1>
        <button phx-click="back_to_home" class="text-xs font-semibold opacity-75 hover:opacity-100">
          ← Back to Home
        </button>
      </div>

      <div class="grid grid-cols-1 md:grid-cols-2 gap-4">
        <%= for {property, unit} <- @booked_items do %>
          <div class={[
            "rounded-2xl border p-5 flex items-center justify-between gap-4",
            if(@theme == :dark,
              do: "bg-[#111B2B] border-[#1F2E45]",
              else: "bg-white border-[#E6DDD0]"
            )
          ]}>
            <div>
              <span class="px-2 py-0.5 rounded bg-emerald-600 text-white text-[11px] font-semibold">
                Active Move-In
              </span>
              <h3 class="font-serif font-bold text-lg mt-2">{unit.title}</h3>
              <p class="text-xs opacity-70">{property.name} · {property.address}</p>
              <p class="font-mono text-xs mt-2">Keyless Entry PIN: <strong>#4829</strong></p>
            </div>
            <span class="font-mono font-bold text-sm">{unit.price}</span>
          </div>
        <% end %>
      </div>
    </section>
    """
  end

  defp inquiries_view(assigns) do
    ~H"""
    <section class="space-y-4">
      <div class="flex items-center justify-between">
        <h1 class="font-serif font-bold text-2xl">Inquiries (2)</h1>
        <button phx-click="back_to_home" class="text-xs font-semibold opacity-75 hover:opacity-100">
          ← Back to Home
        </button>
      </div>

      <div class="space-y-3">
        <div class={[
          "rounded-2xl border p-5",
          if(@theme == :dark, do: "bg-[#111B2B] border-[#1F2E45]", else: "bg-white border-[#E6DDD0]")
        ]}>
          <div class="flex items-center justify-between">
            <h3 class="font-semibold text-sm">Harborview Mews Leasing Desk</h3>
            <span class="text-xs opacity-60">12 min ago</span>
          </div>
          <p class="text-xs opacity-80 mt-1">
            Your keyless access code for Unit 2B activates automatically at 2:00 PM today.
          </p>
        </div>

        <div class={[
          "rounded-2xl border p-5",
          if(@theme == :dark, do: "bg-[#111B2B] border-[#1F2E45]", else: "bg-white border-[#E6DDD0]")
        ]}>
          <div class="flex items-center justify-between">
            <h3 class="font-semibold text-sm">Saltmarsh Studios</h3>
            <span class="text-xs opacity-60">Yesterday</span>
          </div>
          <p class="text-xs opacity-80 mt-1">
            Tour confirmation: Studio 101 is available for self-guided viewing anytime before 6:00 PM.
          </p>
        </div>
      </div>
    </section>
    """
  end

  defp saved_properties_view(assigns) do
    ~H"""
    <section class="space-y-4">
      <h1 class="font-serif font-bold text-2xl">Saved Properties</h1>
      <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
        <%= for property <- @properties do %>
          <article class="rounded-2xl border border-current/10 overflow-hidden">
            <button type="button" phx-click="select_property" phx-value-id={property.id} class="block w-full text-left">
              <img src={property.image} alt={property.name} class="w-full aspect-[16/10] object-cover" />
              <div class="p-4">
                <h2 class="font-serif font-bold">{property.name}</h2>
                <p class="mt-1 text-xs opacity-70">{property.address} · {property.distance}</p>
                <p class="mt-2 text-xs font-semibold">{property.open_units} units open · From {property.min_price}</p>
              </div>
            </button>
            <button type="button" phx-click="toggle_saved_property" phx-value-id={property.id} class="px-4 pb-4 text-xs font-semibold">Remove saved property</button>
          </article>
        <% end %>
      </div>
      <p :if={@properties == []} class="text-sm opacity-70">You haven’t saved any properties yet.</p>
    </section>
    """
  end

  defp public_property(property) do
    units = property.units
    images = property.property_images
    cover = property.cover_image_url || case Enum.find(images, & &1.is_cover) || List.first(images) do
      nil -> nil
      image -> image.image_url
    end
    image_urls =
      [cover | Enum.map(images, & &1.image_url)]
      |> Enum.filter(&(is_binary(&1) and &1 != ""))
      |> Enum.uniq()
    prices = Enum.map(units, &(&1.monthly_price || &1.day_price || &1.night_price || &1.sale_price)) |> Enum.reject(&is_nil/1)
    public_units = Enum.map(units, &public_unit/1)
    available = Enum.count(public_units, &(&1.status == :available))
    purposes =
      units
      |> Enum.map(&purpose_label(&1.purpose))
      |> Enum.uniq()
    min_price = case Enum.min(prices, fn -> nil end) do nil -> "Not listed"; price -> "KSh #{price}" end
    %{id: property.id, name: property.title, address: property.location, city: property.location, distance: "", image: cover || "", images: image_urls, open_units: available, total_units: length(units), min_price: min_price, units: public_units, purposes: purposes, purpose_keys: Enum.map(units, &(String.downcase(to_string(&1.purpose)))) |> Enum.uniq(), description: "Available units at this property", move_in_access: "Keyless entry", saved?: false}
  end

  defp public_unit(unit) do
    status = if String.downcase(unit.status || "") in ["available", "vacant"], do: :available, else: :unavailable
    images = unit.unit_images
    {price, price_detail} =
      case unit.purpose do
        "airbnb" when not is_nil(unit.night_price) -> {unit.night_price, "KSh #{unit.night_price} per night"}
        "airbnb" when not is_nil(unit.day_price) -> {unit.day_price, "KSh #{unit.day_price} per day"}
        "rent" when not is_nil(unit.monthly_price) -> {unit.monthly_price, "KSh #{unit.monthly_price} per month"}
        "buy" when not is_nil(unit.sale_price) -> {unit.sale_price, "KSh #{unit.sale_price} sale price"}
        _ -> {nil, "Price not set"}
      end

    features =
      [if(unit.wifi, do: "Wi-Fi"), if(unit.tv, do: "TV"), if(unit.music_system, do: "Music system")]
      |> Enum.reject(&is_nil/1)

    %{
      id: unit.id,
      title: unit.name,
      status: status,
      purpose: purpose_label(unit.purpose),
      image: case List.first(images) do nil -> ""; image -> image.image_url end,
      photos_count: length(images),
      price: if(price, do: "KSh #{price}", else: "Price not set"),
      price_detail: price_detail,
      specs: purpose_label(unit.purpose),
      features: features,
      mobile_sub: unit.notes || "",
      desktop_sub: unit.notes || "",
      availability_text: if(status == :available, do: "Available now", else: "Currently unavailable")
    }
  end

  defp purpose_label("airbnb"), do: "Airbnb"
  defp purpose_label("rent"), do: "For rent"
  defp purpose_label("buy"), do: "For sale"
  defp purpose_label(other), do: other |> to_string() |> String.capitalize()

  defp greeting do
    hour = rem(DateTime.utc_now().hour + 3, 24)

    cond do
      hour < 12 -> "Good morning"
      hour < 17 -> "Good afternoon"
      true -> "Good evening"
    end
  end

  defp user_initials(name) do
    name
    |> String.split(~r/\s+/, trim: true)
    |> Enum.take(2)
    |> Enum.map_join(&String.first/1)
    |> String.upcase()
  end

  defp format_location(%{latitude: latitude, longitude: longitude}) do
    "#{Float.round(latitude * 1.0, 2)}, #{Float.round(longitude * 1.0, 2)}"
  end
end
