defmodule HomeWeb.Text.Test do
  use HomeWeb, :live_view
  alias Home.Properties

  @tabs [
    %{id: "airbnb", label: "Airbnb"},
    %{id: "rent", label: "Rent"},
    %{id: "buy", label: "Buy"},
    %{id: "add", label: "Add"}
  ]

  @impl true
  def mount(params, _session, socket) do
    searchable_houses = list_all_houses()
    shared_property_id = parse_id(params["property_id"])
    shared_property = Enum.find(searchable_houses, &(&1.id == shared_property_id))

    tab =
      cond do
        params["tab"] in ["airbnb", "rent", "buy"] ->
          params["tab"]

        shared_property ->
          case Enum.find(shared_property.units, &(&1.purpose in ["airbnb", "rent", "buy"])) do
            %{purpose: purpose} -> purpose
            _ -> "airbnb"
          end

        true ->
          "airbnb"
      end

    houses = list_houses(tab)
    shared_house = Enum.find(houses, &(&1.id == shared_property_id))

    {:ok,
     assign(socket,
       page_title: "HOME | Way to your next home",
       all_houses: houses,
       searchable_houses: searchable_houses,
       houses: houses,
       tabs: @tabs,
       active_tab: tab,
       show_modal: false,
       gallery_house_id: nil,
       selected_unit_view: nil,
       booking_request: nil,
       show_exit_confirmation: false,
       active_carousel: %{},
       liked_houses: MapSet.new(),
       share_house_id: nil,
       copied_share_house_id: nil,
       show_search: false,
       search_query: "",
       # :feed (small cards) or :tiktok (snap scroll)
       view_mode: if(shared_house, do: :tiktok, else: :feed),
       # Tracks active property when expanded
       selected_house_id: if(shared_house, do: shared_house.id, else: nil)
     )}
  end

  defp parse_id(value) when is_binary(value) do
    case Integer.parse(value) do
      {id, ""} -> id
      _ -> nil
    end
  end

  defp parse_id(_value), do: nil

  @impl true
  def handle_event("select_house", %{"id" => id}, socket) do
    house_id = String.to_integer(id)

    {:noreply,
     socket
     |> assign(view_mode: :tiktok, selected_house_id: house_id)
     |> push_event("push_ui_history", %{view: "house", house_id: house_id})
     |> push_event("scroll_to_house", %{id: house_id})}
  end

  def handle_event("toggle_property_like", %{"id" => id}, socket) do
    toggle_house_like(socket, id)
  end

  def handle_event("like_property", %{"id" => id}, socket) do
    with {house_id, ""} <- Integer.parse(id),
         true <- Enum.any?(socket.assigns.houses, &(&1.id == house_id)) do
      {:noreply, assign(socket, :liked_houses, MapSet.put(socket.assigns.liked_houses, house_id))}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("toggle_share_menu", %{"id" => id}, socket) do
    with {house_id, ""} <- Integer.parse(id),
         true <- Enum.any?(socket.assigns.houses, &(&1.id == house_id)) do
      share_house_id = if socket.assigns.share_house_id == house_id, do: nil, else: house_id

      {:noreply, assign(socket, share_house_id: share_house_id, copied_share_house_id: nil)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("close_share_menu", _params, socket) do
    {:noreply, assign(socket, share_house_id: nil, copied_share_house_id: nil)}
  end

  def handle_event("property_link_copied", %{"id" => id}, socket) do
    with {house_id, ""} <- Integer.parse(id),
         true <- socket.assigns.share_house_id == house_id do
      {:noreply, assign(socket, :copied_share_house_id, house_id)}
    else
      _ -> {:noreply, socket}
    end
  end

  @impl true
  def handle_event("show_feed", _params, socket) do
    {:noreply,
     socket
     |> assign(view_mode: :feed, selected_house_id: nil)
     |> push_event("push_ui_history", %{view: "feed"})}
  end

  @impl true
  def handle_event("toggle_search", _params, socket) do
    {:noreply, assign(socket, show_search: !socket.assigns.show_search)}
  end

  def handle_event("close_search", _params, socket) do
    {:noreply, assign(socket, :show_search, false)}
  end

  def handle_event("confirm_app_exit", _params, socket) do
    {:noreply, assign(socket, :show_exit_confirmation, true)}
  end

  def handle_event("cancel_app_exit", _params, socket) do
    {:noreply, assign(socket, :show_exit_confirmation, false)}
  end

  def handle_event("leave_app", _params, socket) do
    {:noreply,
     socket
     |> assign(:show_exit_confirmation, false)
     |> push_event("leave_app_history", %{})}
  end

  @impl true
  def handle_event("set_tab", %{"tab" => "add"}, socket) do
    {:noreply, push_navigate(socket, to: "/verification")}
  end

  def handle_event("set_tab", %{"tab" => tab}, socket) do
    houses = list_houses(tab)
    query = socket.assigns.search_query

    {:noreply,
     socket
     |> assign(
       active_tab: tab,
       all_houses: houses,
       houses: filter_houses(houses, socket.assigns.searchable_houses, query),
       view_mode: :feed,
       selected_house_id: nil
     )
     |> push_event("persist_ui_context", %{view: "feed", active_tab: tab, search_query: query})}
  end

  @impl true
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

  def handle_event("open_modal", _, socket) do
    {:noreply, assign(socket, show_modal: true, booking_request: nil)}
  end

  def handle_event("close_modal", _, socket) do
    {:noreply, assign(socket, show_modal: false, booking_request: nil)}
  end

  @impl true
  def handle_event("open_unit_view", %{"house_id" => house_id, "unit_id" => unit_id}, socket) do
    with {house_id, ""} <- Integer.parse(house_id),
         {unit_id, ""} <- Integer.parse(unit_id),
         house <- Enum.find(socket.assigns.houses, &(&1.id == house_id)),
         unit when not is_nil(unit) <- house && Enum.find(house.units, &(&1.id == unit_id)) do
      replace_history? = not is_nil(socket.assigns.selected_unit_view)

      {:noreply,
       socket
       |> assign(:selected_unit_view, %{house: house, unit: unit, image_index: 0})
       |> push_event("push_ui_history", %{
         view: "unit",
         house_id: house_id,
         unit_id: unit_id,
         replace: replace_history?
       })}
    else
      _ -> {:noreply, put_flash(socket, :error, "Unit details could not be found.")}
    end
  end

  @impl true
  def handle_event("select_unit_photo", %{"index" => index}, socket) do
    with {index, ""} <- Integer.parse(index),
         %{unit: %{images: images}} = selected <- socket.assigns.selected_unit_view,
         true <- index >= 0 and index < length(images) do
      {:noreply, assign(socket, :selected_unit_view, Map.put(selected, :image_index, index))}
    else
      _ -> {:noreply, put_flash(socket, :error, "Unit photo could not be found.")}
    end
  end

  def handle_event("select_property_photo", %{"house_id" => house_id, "index" => index}, socket) do
    with {house_id, ""} <- Integer.parse(house_id),
         {index, ""} <- Integer.parse(index),
         house when not is_nil(house) <- Enum.find(socket.assigns.houses, &(&1.id == house_id)),
         true <- index >= 0 and index < length(house.rooms) do
      {:noreply,
       assign(socket, :active_carousel, Map.put(socket.assigns.active_carousel, house_id, index))}
    else
      _ -> {:noreply, put_flash(socket, :error, "Property photo could not be found.")}
    end
  end

  @impl true
  def handle_event("close_unit_view", _params, socket) do
    {:noreply,
     socket
     |> assign(:selected_unit_view, nil)
     |> push_event("close_unit_history", %{})}
  end

  def handle_event("restore_ui_history", %{"view" => "feed"} = state, socket) do
    socket = restore_browse_context(socket, state)
    {:noreply, assign(socket, view_mode: :feed, selected_house_id: nil, selected_unit_view: nil)}
  end

  def handle_event(
        "restore_ui_history",
        %{"view" => "house", "house_id" => house_id} = state,
        socket
      ) do
    socket = restore_browse_context(socket, state)

    {:noreply,
     socket
     |> assign(view_mode: :tiktok, selected_house_id: house_id, selected_unit_view: nil)
     |> push_event("scroll_to_house", %{id: house_id})}
  end

  def handle_event(
        "restore_ui_history",
        %{"view" => "unit", "house_id" => house_id, "unit_id" => unit_id} = state,
        socket
      ) do
    socket = restore_browse_context(socket, state)
    house = Enum.find(socket.assigns.houses, &(&1.id == house_id))
    unit = house && Enum.find(house.units, &(&1.id == unit_id))

    if unit do
      {:noreply,
       socket
       |> assign(view_mode: :tiktok, selected_house_id: house_id)
       |> assign(:selected_unit_view, %{house: house, unit: unit, image_index: 0})}
    else
      {:noreply, assign(socket, :selected_unit_view, nil)}
    end
  end

  def handle_event("search", %{"query" => query}, socket) do
    query = String.trim(query)

    {:noreply,
     socket
     |> assign(
       search_query: query,
       houses:
         filter_houses(
           socket.assigns.all_houses,
           socket.assigns.searchable_houses,
           query
         ),
       view_mode: :feed,
       selected_house_id: nil
     )
     |> push_event("persist_ui_context", %{
       view: "feed",
       active_tab: socket.assigns.active_tab,
       search_query: query
     })}
  end

  def handle_event("clear_search", _params, socket) do
    {:noreply,
     socket
     |> assign(search_query: "", houses: socket.assigns.all_houses)
     |> push_event("persist_ui_context", %{
       view: "feed",
       active_tab: socket.assigns.active_tab,
       search_query: ""
     })}
  end

  defp restore_browse_context(socket, state) do
    tab = state["active_tab"]
    tab = if tab in ["airbnb", "rent", "buy"], do: tab, else: socket.assigns.active_tab
    query = state["search_query"] || ""
    all_houses = list_houses(tab)

    assign(socket,
      active_tab: tab,
      search_query: query,
      all_houses: all_houses,
      houses: filter_houses(all_houses, socket.assigns.searchable_houses, query)
    )
  end

  defp list_all_houses do
    Enum.flat_map(["airbnb", "rent", "buy"], &list_houses/1)
  end

  defp search_houses(houses, query) when query in [nil, ""], do: houses

  defp filter_houses(tab_houses, _searchable_houses, query) when query in [nil, ""],
    do: tab_houses

  defp filter_houses(_tab_houses, searchable_houses, query),
    do: search_houses(searchable_houses, query)

  defp search_houses(houses, query) do
    normalized_query = String.downcase(query)

    Enum.filter(houses, fn house ->
      searchable =
        [house.address, house.city | Enum.map(house.units, & &1.name)]
        |> Enum.join(" ")
        |> String.downcase()

      String.contains?(searchable, normalized_query)
    end)
  end

  @impl true
  def handle_event("book_unit", _params, socket) do
    case socket.assigns.selected_unit_view do
      %{house: house, unit: %{status: status} = unit} when status in ["available", "vacant"] ->
        {:noreply,
         assign(socket,
           selected_unit_view: nil,
           show_modal: true,
           booking_request: %{house_name: house.address, unit_name: unit.name}
         )}

      _ ->
        {:noreply, put_flash(socket, :error, "This unit is not currently available to book.")}
    end
  end

  def handle_event("open_gallery", %{"house" => house_id}, socket) do
    {:noreply, assign(socket, gallery_house_id: String.to_integer(house_id))}
  end

  def handle_event("close_gallery", _params, socket) do
    house_id = socket.assigns.gallery_house_id

    {:noreply,
     socket
     |> assign(:gallery_house_id, nil)
     |> push_event("scroll_to_house", %{id: house_id})}
  end

  def handle_event("go_settings", _params, socket) do
    {:noreply, push_navigate(socket, to: "/settings")}
  end

  defp toggle_house_like(socket, id) do
    with {house_id, ""} <- Integer.parse(id),
         true <- Enum.any?(socket.assigns.houses, &(&1.id == house_id)) do
      liked_houses = socket.assigns.liked_houses

      liked_houses =
        if MapSet.member?(liked_houses, house_id),
          do: MapSet.delete(liked_houses, house_id),
          else: MapSet.put(liked_houses, house_id)

      {:noreply, assign(socket, :liked_houses, liked_houses)}
    else
      _ -> {:noreply, socket}
    end
  end

  defp list_houses(tab) when tab in ["airbnb", "rent", "buy"] do
    Properties.list_public_properties()
    |> Enum.map(fn property ->
      units = Enum.filter(property.units, &(&1.purpose == tab))
      public_house(property, units, tab)
    end)
    |> Enum.reject(&(&1.units == []))
  end

  defp list_houses(_tab), do: []

  defp list_all_houses do
    Properties.list_public_properties()
    |> Enum.map(&public_house(&1, &1.units, "all"))
  end

  defp public_house(property, property_units, type) do
    units = Enum.map(property_units, &public_unit/1)

    rooms =
      Enum.flat_map(property_units, fn unit ->
        Enum.map(unit.unit_images, fn image ->
          %{
            name: image.label || unit.name,
            image: image.image_url,
            note: image.note || "",
            unit_name: unit.name,
            status: public_unit_status(unit.status)
          }
        end)
      end)

    property_cover =
      property.cover_image_url ||
        case Enum.find(property.property_images, & &1.is_cover) ||
               List.first(property.property_images) do
          nil -> nil
          image -> image.image_url
        end

    rooms =
      case {rooms, property_cover} do
        {[], nil} ->
          [
            %{
              name: property.title,
              image: "https://images.unsplash.com/photo-1600596542815-ffad4c1539a9?w=1200&q=80",
              note: property.location,
              unit_name: property.title,
              status: nil
            }
          ]

        {[], image_url} ->
          [
            %{
              name: property.title,
              image: image_url,
              note: property.location,
              unit_name: property.title,
              status: nil
            }
          ]

        {unit_rooms, image_url} when is_binary(image_url) ->
          [
            %{
              name: property.title,
              image: image_url,
              note: property.location,
              unit_name: property.title,
              status: nil
            }
            | unit_rooms
          ]

        {unit_rooms, _} ->
          unit_rooms
      end

    %{
      id: property.id,
      address: property.title,
      city: property.location,
      unit_count: length(units),
      available_unit_count: Enum.count(units, &(&1.status in ["available", "vacant"])),
      type: type,
      rooms: rooms,
      units: units
    }
  end

  defp public_unit(unit) do
    images =
      Enum.map(unit.unit_images, fn image ->
        %{url: image.image_url, label: image.label, note: image.note}
      end)

    %{
      id: unit.id,
      name: unit.name,
      purpose: unit.purpose,
      status: public_unit_status(unit.status),
      unavailable_until: unit.unavailable_until,
      notes: unit.notes,
      night_price: unit.night_price,
      day_price: unit.day_price,
      monthly_price: unit.monthly_price,
      sale_price: unit.sale_price,
      wifi: unit.wifi,
      tv: unit.tv,
      music_system: unit.music_system,
      images: images,
      cover_image:
        case images do
          [%{url: url} | _] -> url
          [] -> nil
        end
    }
  end

  defp public_unit_price(nil), do: "Not listed"
  defp public_unit_price(amount), do: "KSh #{amount}"

  defp unit_status_text_color(status, "dark") when status in ["available", "vacant"],
    do: "#6ee7b7"

  defp unit_status_text_color("occupied", "dark"), do: "#fda4af"
  defp unit_status_text_color("unavailable", "dark"), do: "#fcd34d"
  defp unit_status_text_color(_status, "dark"), do: "#cbd5e1"

  defp unit_status_text_color(status, _theme) when status in ["available", "vacant"],
    do: "#047857"

  defp unit_status_text_color("occupied", _theme), do: "#be123c"
  defp unit_status_text_color("unavailable", _theme), do: "#a16207"
  defp unit_status_text_color(_status, _theme), do: "#334155"

  defp public_unit_status(status) when is_binary(status), do: String.downcase(status)
  defp public_unit_status(_status), do: "available"

  defp unit_status_class(status) when status in ["available", "vacant"],
    do: "bg-emerald-500/15 text-emerald-300"

  defp unit_status_class("occupied"), do: "bg-rose-500/15 text-rose-300"
  defp unit_status_class("unavailable"), do: "bg-amber-500/15 text-amber-300"
  defp unit_status_class(_status), do: "bg-slate-500/15 text-slate-300"

  def render_unit_cards(assigns) do
    ~H"""
    <div class="mb-4">
      <div class="mb-2 flex items-center justify-between gap-3">
        <h3 class="text-xs font-bold uppercase tracking-widest" style="color: var(--color-text)">
          Units
        </h3>
        <span class="text-[10px] font-mono" style="color: var(--color-text-dim)">
          {@available_unit_count} available
        </span>
      </div>

      <div class={["space-y-3 overflow-y-auto pr-1", if(@compact, do: "max-h-28", else: "max-h-48")]}>
        <%= for unit <- @units do %>
          <button
            id={"unit-card-#{@house_id}-#{unit.id}"}
            type="button"
            phx-click="open_unit_view"
            phx-value-house_id={@house_id}
            phx-value-unit_id={unit.id}
            aria-label={"View unit #{unit.name}"}
            class="grid w-full grid-cols-[64px_1fr] gap-3 rounded-xl p-3 text-left transition hover:bg-white/10 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2"
            style="background: color-mix(in srgb, var(--color-text) 5%, transparent);"
          >
            <%= if unit.cover_image do %>
              <img
                src={unit.cover_image}
                alt={unit.name}
                class="h-16 w-16 rounded-lg object-cover"
                loading="lazy"
              />
            <% else %>
              <div class="flex h-16 w-16 items-center justify-center rounded-lg bg-white/5 text-xl opacity-60">
                🏠
              </div>
            <% end %>

            <div class="min-w-0">
              <div class="flex items-start justify-between gap-2">
                <h4 class="truncate text-sm font-bold" style="color: var(--color-text)">
                  {String.upcase(unit.name)}
                </h4>
                <span class={"shrink-0 rounded-full px-2 py-0.5 text-[9px] font-bold uppercase #{unit_status_class(unit.status)}"}>
                  {unit.status}
                </span>
              </div>
              <p
                class="mt-0.5 text-[10px] uppercase tracking-wide"
                style="color: var(--color-text-dim)"
              >
                {unit.purpose}
                <%= if unit.images != [] do %>
                  · {length(unit.images)} photos
                <% end %>
              </p>
              <%= if unit.notes && String.trim(unit.notes) != "" do %>
                <p
                  class="mt-1 line-clamp-2 text-[10px] leading-relaxed"
                  style="color: var(--color-text-dim)"
                >
                  {unit.notes}
                </p>
              <% end %>
              <%= if unit.status == "unavailable" && unit.unavailable_until do %>
                <p class="mt-1 text-[10px]" style="color: var(--color-text-dim)">
                  Unavailable until {Date.to_iso8601(unit.unavailable_until)}
                </p>
              <% end %>
            </div>
          </button>
        <% end %>
      </div>
    </div>
    """
  end

  def render_small_cards(assigns) do
    ~H"""
    <div class="min-h-[100dvh] w-full max-w-6xl mx-auto px-4 pb-70 pt-28">
      <div class="grid grid-cols-2 md:grid-cols-3 gap-4 md:gap-5">
        <div :if={@houses == []} class="col-span-full py-16 text-center">
          <.icon name="hero-magnifying-glass" class="mx-auto mb-3 h-8 w-8 opacity-60" />
          <p class="text-sm font-semibold" style="color: var(--color-text)">No matching homes</p>
          <p class="mt-1 text-xs" style="color: var(--color-text-dim)">
            Try a different property, location, or unit name.
          </p>
        </div>
        <%= for house <- @houses do %>
          <% first_room = List.first(house.rooms) %>
          <div
            phx-click="select_house"
            phx-value-id={house.id}
            class="glass-panel rounded-2xl overflow-hidden cursor-pointer transition-all duration-300 hover:scale-[1.02] active:scale-95 flex flex-col group border"
            style="border-color: color-mix(in srgb, var(--accent-1) 15%, transparent);"
          >
            <div class="relative aspect-[5/4] w-full overflow-hidden bg-black/20">
              <img
                src={first_room.image}
                alt={house.address}
                class="w-full h-full object-cover transition-transform duration-500 group-hover:scale-105"
                loading="lazy"
              />
              <div class="absolute inset-0 bg-linear-to-t from-black/60 via-transparent to-transparent">
              </div>

              <div
                class="absolute top-2 left-2 px-2 py-0.5 rounded-full text-[9px] font-mono font-bold uppercase tracking-wider glass-panel border"
                style="color: var(--accent-1); border-color: color-mix(in srgb, var(--accent-1) 30%, transparent);"
              >
                {house.type}
              </div>
            </div>

            <div class="p-4 flex flex-col justify-between flex-1">
              <div>
                <h3
                  class="text-sm md:text-base font-bold font-mono truncate"
                  style="color: var(--color-text)"
                >
                  {house.address}
                </h3>

                <p
                  class="text-xs md:text-sm font-mono truncate"
                  style="color: var(--color-text-dim)"
                >
                  {house.city}
                </p>
              </div>

              <div
                class="flex items-center justify-between mt-3 pt-2 text-[11px] md:text-xs font-mono"
                style="color: var(--color-text-dim)"
              >
                <span>{house.unit_count} units · {house.available_unit_count} available</span>
                <span class="font-bold" style="color: var(--accent-1)">View units</span>
              </div>
            </div>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div
        id="house-finder"
        phx-hook="HouseFinder"
        class={[
          "house-finder",
          if(@theme == "dark", do: "dark-theme", else: "")
        ]}
      >
        {render_main(assigns)}
      </div>
    </Layouts.app>
    """
  end

  def render_main(assigns) do
    ~H"""
    <!-- Center Header -->
    <div
      class="fixed top-[max(1rem,env(safe-area-inset-top))] left-1/2 -translate-x-1/2 z-50 flex w-[min(92vw,34rem)] flex-col items-center gap-3"
      id="app-header"
    >
      <div class="flex items-center" id="app-brand">
        <span
          class="editorial-brand text-3xl md:text-4xl font-normal uppercase tracking-wide"
          style="color: var(--color-text)"
        >
          HOME
        </span>
      </div>

      <div id="search-control" class="relative flex w-full items-center gap-2">
        <div
          class="flex flex-1 items-center justify-center gap-1 rounded-full p-1 bottom-nav-glass shadow-xl"
          id="top-nav"
        >
          <%= for tab <- @tabs do %>
            <button
              phx-click="set_tab"
              phx-value-tab={tab.id}
              class={[
                "min-w-0 flex-1 px-3 py-2 rounded-full text-[11px] md:text-xs font-bold tracking-wide transition-all duration-300 backdrop-blur-md",
                if(@active_tab == tab.id, do: "top-tab-active", else: "top-tab-inactive")
              ]}
            >
              {tab.label}
            </button>
          <% end %>
        </div>
        <!-- SEARCH BUTTON -->
        <button
          phx-click="toggle_search"
          class="shrink-0 w-10 h-10 rounded-full bottom-nav-glass flex items-center justify-center shadow-xl transition-all duration-200 active:scale-90"
          style="color: var(--color-text-dim)"
          aria-label="Search"
        >
          <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
            <path
              stroke-linecap="round"
              stroke-linejoin="round"
              stroke-width="1.5"
              d="M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z"
            />
          </svg>
        </button>
        <!-- SEARCH OVERLAY -->
        <%= if @show_search do %>
          <div class="absolute right-0 top-12 z-[100] w-[min(80vw,20rem)] rounded-2xl p-2 bottom-nav-glass shadow-2xl">
            <form
              id="property-search-form"
              phx-change="search"
              phx-submit="search"
              class="flex items-center gap-2"
            >
              <svg
                class="w-5 h-5 shrink-0"
                fill="none"
                stroke="currentColor"
                viewBox="0 0 24 24"
                style="color: var(--color-text-dim)"
              >
                <path
                  stroke-linecap="round"
                  stroke-linejoin="round"
                  stroke-width="1.5"
                  d="M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z"
                />
              </svg>
              <input
                type="text"
                name="query"
                placeholder="Search homes, locations, units..."
                value={@search_query}
                autocomplete="off"
                phx-debounce="250"
                class="w-full bg-transparent border-none outline-none text-sm"
                style="color: var(--color-text)"
              />
              <button type="submit" class="sr-only">Search</button>
              <button
                :if={@search_query != ""}
                type="button"
                phx-click="clear_search"
                class="shrink-0 rounded-full p-1 transition hover:bg-black/5"
                style="color: var(--color-text-dim)"
                aria-label="Clear search"
              >
                <svg
                  xmlns="http://www.w3.org/2000/svg"
                  fill="none"
                  viewBox="0 0 24 24"
                  stroke="currentColor"
                  class="h-4 w-4"
                >
                  <path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    stroke-width="2"
                    d="M6 18 18 6M6 6l12 12"
                  />
                </svg>
              </button>
            </form>
          </div>
        <% end %>
      </div>
    </div>
    <!-- Bottom Navigation -->
    <nav
      id="bottom-nav"
      class="property-bottom-nav fixed left-1/2 z-80 flex -translate-x-1/2 items-center justify-evenly rounded-3xl shadow-2xl bottom-nav-glass"
      aria-label="Primary navigation"
    >
      <button
        id="bottom-home-button"
        type="button"
        phx-click="show_feed"
        class="bottom-nav-item flex flex-1 flex-col items-center justify-center font-semibold transition focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-500"
        style="color: var(--color-text)"
        aria-label="Home"
      >
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20" fill="currentColor">
          <path d="M14.916 2.404a.75.75 0 0 1-.32 1.011l-.596.31V17a1 1 0 0 1-1 1h-2.26a.75.75 0 0 1-.75-.75v-3.5a.75.75 0 0 0-.75-.75H6.75a.75.75 0 0 0-.75.75v3.5a.75.75 0 0 1-.75.75h-3.5a.75.75 0 0 1 0-1.5H2V9.957a.75.75 0 0 1-.596-1.372L2 8.275V5.75a.75.75 0 0 1 1.5 0v1.745l10.404-5.41a.75.75 0 0 1 1.012.319ZM15.861 8.57a.75.75 0 0 1 .736-.025l1.999 1.04A.75.75 0 0 1 18 10.957V16.5h.25a.75.75 0 0 1 0 1.5h-2a.75.75 0 0 1-.75-.75V9.21a.75.75 0 0 1 .361-.64Z" />
        </svg>
        <span class="tracking-wide">HOME</span>
      </button>
      <button
        id="bottom-saved-button"
        type="button"
        class="bottom-nav-item flex flex-1 flex-col items-center justify-center font-semibold transition focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-500"
        style="color: var(--color-text)"
        aria-label="Saved"
      >
        <svg
          xmlns="http://www.w3.org/2000/svg"
          fill="none"
          viewBox="0 0 24 24"
          stroke-width="1.5"
          stroke="currentColor"
        >
          <path
            stroke-linecap="round"
            stroke-linejoin="round"
            d="M17.593 3.322c1.1.128 1.907 1.077 1.907 2.185V21L12 17.25 4.5 21V5.507c0-1.108.806-2.057 1.907-2.185a48.507 48.507 0 0 1 11.186 0Z"
          />
        </svg>
        <span class="tracking-wide">SAVED</span>
      </button>
      <button
        id="bottom-settings-button"
        type="button"
        phx-click="go_settings"
        class="bottom-nav-item flex flex-1 flex-col items-center justify-center font-semibold transition focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-500"
        style="color: var(--color-text)"
        aria-label="Settings"
      >
        <svg
          xmlns="http://www.w3.org/2000/svg"
          fill="none"
          viewBox="0 0 24 24"
          stroke-width="1.5"
          stroke="currentColor"
        >
          <path
            stroke-linecap="round"
            stroke-linejoin="round"
            d="M10.325 4.317c.426-1.756 2.924-1.756 3.35 0a1.724 1.724 0 002.573 1.066c1.543-.94 3.31.827 2.37 2.37a1.724 1.724 0 001.065 2.573c1.756.426 1.756 2.924 0 3.35a1.724 1.724 0 00-1.066 2.573c.94 1.543-.827 3.31-2.37 2.37a1.724 1.724 0 00-2.573 1.065c-.426 1.756-2.924 1.756-3.35 0a1.724 1.724 0 00-2.573-1.066c-1.543.94-3.31-.827-2.37-2.37a1.724 1.724 0 00-1.065-2.573c-1.756-.426-1.756-2.924 0-3.35a1.724 1.724 0 001.066-2.573c-.94-1.543.827-3.31 2.37-2.37.996.608 2.296.07 2.573-1.065z"
          />
          <path stroke-linecap="round" stroke-linejoin="round" d="M15 12a3 3 0 11-6 0 3 3 0 016 0z" />
        </svg>
        <span class="tracking-wide">SETTINGS</span>
      </button>
    </nav>

    <%= if @gallery_house_id do %>
      <% gallery_house = Enum.find(@houses, &(&1.id == @gallery_house_id)) %>
      <%= if gallery_house do %>
        <div
          id="image-gallery-overlay"
          class="fixed inset-0 z-70 flex items-center justify-center p-4 md:p-8"
          style="background: rgba(0,0,0,0.42); backdrop-filter: blur(10px);"
          phx-click="close_gallery"
        >
          <div
            class="relative h-full w-full max-w-6xl overflow-hidden rounded-3xl border"
            style="border-color: color-mix(in srgb, var(--accent-1) 50%, transparent); background: color-mix(in srgb, var(--color-bg) 70%, transparent);"
            phx-click=""
          >
            <div class="absolute left-4 right-4 top-4 z-10 flex items-center justify-between gap-3">
              <div class="glass-panel rounded-2xl px-4 py-3">
                <h3 class="font-mono text-sm font-bold" style="color: var(--color-text)">
                  {gallery_house.address}
                </h3>

                <p class="text-xs" style="color: var(--color-text-dim)">{gallery_house.city}</p>
              </div>

              <button
                id="close-gallery-button"
                phx-click="close_gallery"
                class="glass-panel flex h-11 w-11 items-center justify-center rounded-full transition hover:scale-105 active:scale-95"
                style="color: var(--color-text)"
                aria-label="Close gallery"
              >
                <svg
                  xmlns="http://www.w3.org/2000/svg"
                  viewBox="0 0 20 20"
                  fill="currentColor"
                  class="size-5"
                >
                  <path d="M3.28 2.22a.75.75 0 0 0-1.06 1.06L5.44 6.5H2.75a.75.75 0 0 0 0 1.5h4.5A.75.75 0 0 0 8 7.25v-4.5a.75.75 0 0 0-1.5 0v2.69L3.28 2.22ZM13.5 2.75a.75.75 0 0 0-1.5 0v4.5c0 .414.336.75.75.75h4.5a.75.75 0 0 0 0-1.5h-2.69l3.22-3.22a.75.75 0 0 0-1.06-1.06L13.5 5.44V2.75ZM3.28 17.78l3.22-3.22v2.69a.75.75 0 0 0 1.5 0v-4.5a.75.75 0 0 0-.75-.75h-4.5a.75.75 0 0 0 0 1.5h2.69l-3.22 3.22a.75.75 0 1 0 1.06 1.06ZM13.5 14.56l3.22 3.22a.75.75 0 1 0 1.06-1.06l-3.22-3.22h2.69a.75.75 0 0 0 0-1.5h-4.5a.75.75 0 0 0-.75.75v4.5a.75.75 0 0 0 1.5 0v-2.69Z" />
                </svg>
              </button>
            </div>

            <div
              id="gallery-images"
              class="h-full snap-y snap-mandatory overflow-y-auto scroll-smooth"
            >
              <%= for room <- gallery_house.rooms do %>
                <figure class="relative flex min-h-full snap-start items-center justify-center p-3 md:p-8">
                  <img
                    src={room.image}
                    alt={room.name}
                    class="max-h-[86vh] w-full rounded-2xl object-contain shadow-2xl"
                    loading="lazy"
                  />
                  <figcaption class="glass-panel absolute bottom-24 left-1/2 max-h-36 w-[min(88vw,42rem)] -translate-x-1/2 overflow-y-auto overscroll-contain rounded-2xl p-4 touch-pan-y">
                    <p
                      class="mb-1 text-xs font-bold uppercase tracking-widest"
                      style="color: var(--accent-1)"
                    >
                      {room.name}
                    </p>

                    <p class="text-sm leading-relaxed" style="color: var(--color-text)">
                      {room.note}
                    </p>
                  </figcaption>
                </figure>
              <% end %>
            </div>
          </div>
        </div>
      <% end %>
    <% end %>
    <%= if @selected_unit_view do %>
      <% selected_house = @selected_unit_view.house %>
      <% selected_unit = @selected_unit_view.unit %>
      <% can_book = selected_unit.status in ["available", "vacant"] %>
      <% amenities =
        Enum.filter(
          [
            {"Wi-Fi", selected_unit.wifi},
            {"Television", selected_unit.tv},
            {"Music system", selected_unit.music_system}
          ],
          fn {_label, included?} -> included? end
        ) %>
      <div
        id="unit-detail-overlay"
        class="fixed inset-0 z-80 flex items-center justify-center p-[3px]"
        style={
          if @theme == "dark",
            do: "background: rgba(0,0,0,0.72); backdrop-filter: blur(14px);",
            else: "background: rgba(15,23,42,0.28); backdrop-filter: blur(6px);"
        }
        phx-click="close_unit_view"
      >
        <div
          id="unit-detail-modal"
          role="dialog"
          aria-modal="true"
          aria-label={"Details for #{selected_unit.name}"}
          class="glass-panel flex h-[calc(100dvh-6px)] max-h-[calc(100dvh-6px)] w-full max-w-6xl flex-col overflow-hidden rounded-2xl border shadow-2xl"
          style={
            if @theme == "dark",
              do: "--color-text: #f8fafc; --color-text-dim: #cbd5e1;",
              else: "--color-text: #171717; --color-text-dim: #404040;"
          }
          phx-click=""
        >
          <header
            class="flex shrink-0 items-center justify-between gap-3 border-b p-3 pt-[max(1rem,env(safe-area-inset-top))] md:gap-4 md:p-5 md:pt-[max(1rem,env(safe-area-inset-top))]"
            style="border-color: var(--glass-border)"
          >
            <div class="flex min-w-0 items-center gap-3">
              <span
                class="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl"
                style="background: color-mix(in srgb, var(--accent-1) 15%, transparent); color: var(--accent-1);"
              >
                <svg
                  class="h-5 w-5"
                  viewBox="0 0 24 24"
                  fill="none"
                  stroke="currentColor"
                  stroke-width="1.8"
                  stroke-linecap="round"
                  stroke-linejoin="round"
                  aria-hidden="true"
                >
                  <path d="m3 10 9-7 9 7v10a1 1 0 0 1-1 1h-5v-7H9v7H4a1 1 0 0 1-1-1z" />
                </svg>
              </span>
              <div class="min-w-0">
                <p
                  class="mb-0.5 text-[9px] font-bold uppercase tracking-[0.2em]"
                  style="color: var(--accent-1)"
                >
                  Apartment
                </p>
                <h2
                  class="truncate text-xl font-extrabold leading-tight tracking-tight md:text-2xl"
                  style="color: var(--color-text)"
                >
                  {String.upcase(selected_unit.name)}
                </h2>
                <p class="mt-1 truncate text-[11px]" style="color: var(--color-text-dim)">
                  {selected_house.address} · {selected_house.city}
                </p>
              </div>
            </div>
            <div class="flex shrink-0 items-center gap-3">
              <span
                class={"rounded-full px-3 py-1 text-xs font-semibold capitalize #{unit_status_class(selected_unit.status)}"}
                style={"color: #{unit_status_text_color(selected_unit.status, @theme)}"}
              >
                {selected_unit.status}
              </span>
              <button
                id="close-unit-detail"
                type="button"
                phx-click="close_unit_view"
                class="flex h-10 w-10 items-center justify-center rounded-full border transition hover:scale-105"
                style="border-color: var(--glass-border); color: var(--color-text)"
                aria-label="Close unit details"
              >
                <svg
                  xmlns="http://www.w3.org/2000/svg"
                  viewBox="0 0 24 24"
                  fill="none"
                  stroke="currentColor"
                  stroke-width="2"
                  class="h-5 w-5"
                  aria-hidden="true"
                >
                  <path stroke-linecap="round" stroke-linejoin="round" d="M6 6l12 12M18 6 6 18" />
                </svg>
              </button>
            </div>
          </header>

          <div
            id="unit-detail-content"
            class="min-h-0 flex-1 overflow-y-auto overscroll-y-contain"
          >
            <section class="p-3 md:p-6">
              <div
                id={"unit-featured-photo-#{selected_unit.id}"}
                phx-hook="UnitPhotoGallery"
                data-selected-index={@selected_unit_view.image_index}
                class="relative flex h-[38dvh] min-h-56 max-h-[46dvh] snap-x snap-mandatory overflow-x-auto overscroll-x-contain rounded-2xl bg-black/20 touch-pan-x md:h-[42dvh] md:max-h-[48dvh] md:rounded-3xl"
                style="scrollbar-width: none; scroll-behavior: smooth;"
              >
                <%= if selected_unit.images == [] do %>
                  <div
                    class="flex h-full w-full shrink-0 snap-center items-center justify-center px-6 text-center text-sm"
                    style="color: var(--color-text-dim)"
                  >
                    <div>
                      <svg
                        class="mb-3 h-10 w-10"
                        viewBox="0 0 24 24"
                        fill="none"
                        stroke="currentColor"
                        stroke-width="1.8"
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        aria-hidden="true"
                      >
                        <path d="m3 10 9-7 9 7v10a1 1 0 0 1-1 1h-5v-7H9v7H4a1 1 0 0 1-1-1z" />
                      </svg>
                      <p>No photos have been added for this unit yet.</p>
                    </div>
                  </div>
                <% else %>
                  <%= for {image, index} <- Enum.with_index(selected_unit.images) do %>
                    <div class="relative flex h-full w-full shrink-0 snap-center items-center justify-center">
                      <img
                        src={image.url}
                        alt={image.label || selected_unit.name}
                        class="h-full w-full object-cover"
                        loading={if index == 0, do: "eager", else: "lazy"}
                      />
                      <span
                        class="absolute right-4 top-4 rounded-full px-3 py-1 text-xs font-semibold"
                        style="background: rgba(0,0,0,0.68); color: white;"
                      >
                        {index + 1} / {length(selected_unit.images)}
                      </span>
                      <div
                        id={
                          if index == @selected_unit_view.image_index,
                            do: "unit-photo-note",
                            else: nil
                        }
                        class="absolute bottom-3 left-3 right-3 rounded-2xl border border-white/15 bg-black/65 p-3 shadow-2xl backdrop-blur-md md:bottom-5 md:left-5 md:right-5 md:p-4"
                      >
                        <p
                          class="mb-1 text-[10px] font-bold uppercase tracking-widest"
                          style="color: var(--accent-1)"
                        >
                          {if image.label && String.trim(image.label) != "",
                            do: image.label,
                            else: String.upcase(selected_unit.name)}
                        </p>
                        <p class="line-clamp-3 text-xs leading-relaxed text-white md:text-sm">
                          {if image.note && String.trim(image.note) != "",
                            do: image.note,
                            else: "No notes have been added for this photo."}
                        </p>
                      </div>
                    </div>
                  <% end %>
                <% end %>
              </div>

              <%= if length(selected_unit.images) > 1 do %>
                <div
                  id={"unit-photo-chooser-#{selected_unit.id}"}
                  role="group"
                  aria-label="Choose a unit photo"
                  class="mt-2 flex gap-1.5 overflow-x-auto overscroll-x-contain pb-2 touch-pan-x"
                  style="scrollbar-width: thin; scrollbar-color: var(--accent-1) transparent;"
                >
                  <%= for {image, index} <- Enum.with_index(selected_unit.images) do %>
                    <button
                      id={"select-unit-photo-#{selected_unit.id}-#{index}"}
                      type="button"
                      phx-click="select_unit_photo"
                      phx-value-index={index}
                      aria-label={"Show #{image.label || "unit photo"}"}
                      aria-pressed={index == @selected_unit_view.image_index}
                      class="relative h-10 w-14 shrink-0 overflow-hidden rounded-lg border-2 transition hover:opacity-100 md:h-12 md:w-16"
                      style={
                        if index == @selected_unit_view.image_index,
                          do: "border-color: var(--accent-1); opacity: 1;",
                          else: "border-color: var(--glass-border); opacity: 0.62;"
                      }
                    >
                      <img src={image.url} alt="" class="h-full w-full object-cover" loading="lazy" />
                    </button>
                  <% end %>
                </div>
              <% end %>

              <%= if length(selected_house.units) > 1 do %>
                <nav
                  id="unit-detail-selector"
                  aria-label="Choose another unit"
                  class="mt-4 border-t px-1 py-3 md:px-0"
                  style="border-color: var(--glass-border)"
                >
                  <p
                    class="mb-2 text-[10px] font-bold uppercase tracking-widest"
                    style="color: var(--color-text-dim)"
                  >
                    Units in this property
                  </p>
                  <div class="flex gap-2 overflow-x-auto overscroll-x-contain pb-1 touch-pan-x">
                    <%= for unit <- selected_house.units do %>
                      <button
                        id={"switch-unit-#{unit.id}"}
                        type="button"
                        phx-click="open_unit_view"
                        phx-value-house_id={selected_house.id}
                        phx-value-unit_id={unit.id}
                        aria-pressed={unit.id == selected_unit.id}
                        class="flex min-w-40 shrink-0 items-center gap-2 rounded-xl border p-2 text-left transition hover:bg-white/10"
                        style={
                          if unit.id == selected_unit.id,
                            do:
                              "border-color: var(--accent-1); background: color-mix(in srgb, var(--accent-1) 10%, transparent);",
                            else: "border-color: var(--glass-border);"
                        }
                      >
                        <%= if unit.cover_image do %>
                          <img
                            src={unit.cover_image}
                            alt=""
                            class="h-10 w-10 shrink-0 rounded-lg object-cover"
                            loading="lazy"
                          />
                        <% else %>
                          <span class="flex h-10 w-10 shrink-0 items-center justify-center rounded-lg bg-white/5">
                            <svg
                              class="h-5 w-5"
                              viewBox="0 0 24 24"
                              fill="none"
                              stroke="currentColor"
                              stroke-width="1.8"
                              stroke-linecap="round"
                              stroke-linejoin="round"
                              aria-hidden="true"
                            >
                              <path d="m3 10 9-7 9 7v10a1 1 0 0 1-1 1h-5v-7H9v7H4a1 1 0 0 1-1-1z" />
                            </svg>
                          </span>
                        <% end %>
                        <span class="min-w-0">
                          <span
                            class="block truncate text-xs font-semibold"
                            style="color: var(--color-text)"
                          >
                            {String.upcase(unit.name)}
                          </span>
                          <span
                            class="block truncate text-[10px] capitalize"
                            style={"color: #{unit_status_text_color(unit.status, @theme)}"}
                          >
                            {unit.status}
                          </span>
                        </span>
                      </button>
                    <% end %>
                  </div>
                </nav>
              <% end %>
            </section>

            <section
              class="border-t px-4 py-5 md:px-7 md:py-6"
              style="border-color: var(--glass-border)"
            >
              <div class="grid grid-cols-1 gap-4">
                <div
                  class="order-2 rounded-2xl border p-4 md:p-5"
                  style="border-color: var(--glass-border); background: color-mix(in srgb, var(--accent-1) 3%, transparent);"
                >
                  <h3
                    class="mb-3 text-xs font-bold uppercase tracking-widest"
                    style="color: var(--accent-1)"
                  >
                    About this unit
                  </h3>
                  <p
                    class="whitespace-pre-line text-sm leading-relaxed"
                    style="color: var(--color-text)"
                  >
                    {if(selected_unit.notes && String.trim(selected_unit.notes) != "",
                      do: selected_unit.notes,
                      else: "No additional notes for this unit."
                    )}
                  </p>

                  <div class="mt-6">
                    <h4
                      class="mb-3 text-xs font-bold uppercase tracking-widest"
                      style="color: var(--color-text-dim)"
                    >
                      Amenities
                    </h4>
                    <%= if amenities == [] do %>
                      <p class="text-sm" style="color: var(--color-text-dim)">
                        No amenities listed for this unit.
                      </p>
                    <% else %>
                      <div class="grid grid-cols-2 gap-3 sm:grid-cols-3">
                        <%= for {label, _included?} <- amenities do %>
                          <div
                            class="flex min-h-20 flex-col items-center justify-center gap-2 rounded-2xl border p-3 text-center transition hover:-translate-y-0.5"
                            style="border-color: var(--glass-border); background: color-mix(in srgb, var(--accent-1) 6%, transparent);"
                          >
                            <span
                              class="flex h-9 w-9 items-center justify-center rounded-xl"
                              style="background: color-mix(in srgb, var(--accent-1) 15%, transparent); color: var(--accent-1);"
                            >
                              <%= cond do %>
                                <% label == "Wi-Fi" -> %>
                                  <svg
                                    class="h-5 w-5"
                                    viewBox="0 0 24 24"
                                    fill="none"
                                    stroke="currentColor"
                                    stroke-width="1.8"
                                    stroke-linecap="round"
                                    stroke-linejoin="round"
                                    aria-hidden="true"
                                  >
                                    <path d="M2.5 8.8a14.5 14.5 0 0 1 19 0" />
                                    <path d="M5.7 12a9.5 9.5 0 0 1 12.6 0" />
                                    <path d="M8.9 15.2a4.8 4.8 0 0 1 6.2 0" />
                                    <circle
                                      cx="12"
                                      cy="18.5"
                                      r=".8"
                                      fill="currentColor"
                                      stroke="none"
                                    />
                                  </svg>
                                <% label == "Television" -> %>
                                  <svg
                                    class="h-5 w-5"
                                    viewBox="0 0 24 24"
                                    fill="none"
                                    stroke="currentColor"
                                    stroke-width="1.8"
                                    stroke-linecap="round"
                                    stroke-linejoin="round"
                                    aria-hidden="true"
                                  >
                                    <rect x="3" y="5" width="18" height="13" rx="2" />
                                    <path d="m8 21 4-3 4 3" />
                                  </svg>
                                <% true -> %>
                                  <svg
                                    class="h-5 w-5"
                                    viewBox="0 0 24 24"
                                    fill="none"
                                    stroke="currentColor"
                                    stroke-width="1.8"
                                    stroke-linecap="round"
                                    stroke-linejoin="round"
                                    aria-hidden="true"
                                  >
                                    <path d="M9 18V5l12-2v13" />
                                    <circle cx="6" cy="18" r="3" />
                                    <circle cx="18" cy="16" r="3" />
                                  </svg>
                              <% end %>
                            </span>
                            <span
                              class="text-xs font-semibold"
                              style="color: var(--color-text)"
                            >
                              {label}
                            </span>
                          </div>
                        <% end %>
                      </div>
                    <% end %>
                  </div>
                </div>

                <div
                  class="order-1 rounded-2xl border p-4 md:p-5"
                  style="border-color: var(--glass-border); background: color-mix(in srgb, var(--accent-1) 3%, transparent);"
                >
                  <h3
                    class="mb-3 text-xs font-bold uppercase tracking-widest"
                    style="color: var(--accent-1)"
                  >
                    Listing details
                  </h3>
                  <div class="grid grid-cols-2 gap-3">
                    <div
                      class="rounded-2xl border p-3 md:p-4"
                      style="border-color: var(--glass-border); background: rgba(148,163,184,0.045);"
                    >
                      <div class="mb-2 flex items-center gap-2">
                        <span style="color: var(--accent-1)">
                          <.icon name="hero-home-modern" class="h-5 w-5" />
                        </span>
                        <span
                          class="text-xs font-semibold"
                          style="color: var(--color-text-dim)"
                        >
                          Listing type
                        </span>
                      </div>
                      <p
                        class="text-sm font-bold capitalize"
                        style="color: var(--color-text)"
                      >
                        {selected_unit.purpose}
                      </p>
                    </div>
                    <div
                      class="rounded-2xl border p-3 md:p-4"
                      style="border-color: var(--glass-border); background: rgba(148,163,184,0.045);"
                    >
                      <div class="mb-2 flex items-center gap-2">
                        <span style={"color: #{unit_status_text_color(selected_unit.status, @theme)}"}>
                          <.icon name="hero-check-circle" class="h-5 w-5" />
                        </span>
                        <span
                          class="text-xs font-semibold"
                          style="color: var(--color-text-dim)"
                        >
                          Availability
                        </span>
                      </div>
                      <p
                        class="text-sm font-bold capitalize"
                        style={"color: #{unit_status_text_color(selected_unit.status, @theme)}"}
                      >
                        {selected_unit.status}
                      </p>
                      <p
                        :if={selected_unit.unavailable_until}
                        class="mt-1 text-xs"
                        style="color: var(--color-text-dim)"
                      >
                        Until {Date.to_iso8601(selected_unit.unavailable_until)}
                      </p>
                    </div>

                    <%= case selected_unit.purpose do %>
                      <% "airbnb" -> %>
                        <div
                          class="rounded-2xl border p-3 md:p-4"
                          style="border-color: var(--glass-border); background: rgba(148,163,184,0.045);"
                        >
                          <div class="mb-2 flex items-center gap-2">
                            <span style="color: var(--accent-1)">
                              <.icon name="hero-moon" class="h-5 w-5" />
                            </span>
                            <span
                              class="text-xs font-semibold"
                              style="color: var(--color-text-dim)"
                            >
                              Per night
                            </span>
                          </div>
                          <p class="text-sm font-bold" style="color: var(--color-text)">
                            {public_unit_price(selected_unit.night_price)}
                          </p>
                        </div>
                        <div
                          class="rounded-2xl border p-3 md:p-4"
                          style="border-color: var(--glass-border); background: rgba(148,163,184,0.045);"
                        >
                          <div class="mb-2 flex items-center gap-2">
                            <span style="color: var(--accent-1)">
                              <.icon name="hero-sun" class="h-5 w-5" />
                            </span>
                            <span
                              class="text-xs font-semibold"
                              style="color: var(--color-text-dim)"
                            >
                              Per day
                            </span>
                          </div>
                          <p class="text-sm font-bold" style="color: var(--color-text)">
                            {public_unit_price(selected_unit.day_price)}
                          </p>
                        </div>
                      <% "buy" -> %>
                        <div
                          class="rounded-2xl border p-3 md:p-4"
                          style="border-color: var(--glass-border); background: rgba(148,163,184,0.045);"
                        >
                          <div class="mb-2 flex items-center gap-2">
                            <span style="color: var(--accent-1)">
                              <.icon name="hero-banknotes" class="h-5 w-5" />
                            </span>
                            <span
                              class="text-xs font-semibold"
                              style="color: var(--color-text-dim)"
                            >
                              Sale price
                            </span>
                          </div>
                          <p class="text-sm font-bold" style="color: var(--color-text)">
                            {public_unit_price(selected_unit.sale_price)}
                          </p>
                        </div>
                      <% "rent" -> %>
                        <div
                          class="rounded-2xl border p-3 md:p-4"
                          style="border-color: var(--glass-border); background: rgba(148,163,184,0.045);"
                        >
                          <div class="mb-2 flex items-center gap-2">
                            <span style="color: var(--accent-1)">
                              <.icon name="hero-banknotes" class="h-5 w-5" />
                            </span>
                            <span
                              class="text-xs font-semibold"
                              style="color: var(--color-text-dim)"
                            >
                              Monthly rent
                            </span>
                          </div>
                          <p class="text-sm font-bold" style="color: var(--color-text)">
                            {public_unit_price(selected_unit.monthly_price)}
                          </p>
                        </div>
                      <% _ -> %>
                    <% end %>
                  </div>
                </div>
              </div>
            </section>
          </div>

          <footer
            class="shrink-0 border-t p-2 pb-[max(1rem,env(safe-area-inset-bottom))] md:p-3 md:pb-[max(1rem,env(safe-area-inset-bottom))]"
            style="border-color: var(--glass-border)"
          >
            <button
              id="book-unit-button"
              type="button"
              phx-click="book_unit"
              disabled={!can_book}
              class="flex min-h-11 w-full items-center justify-center rounded-2xl border px-6 py-2.5 text-sm font-semibold transition hover:-translate-y-0.5 disabled:cursor-not-allowed disabled:opacity-50"
              style="border-color: var(--glass-border); background: color-mix(in srgb, var(--accent-1) 6%, transparent); color: var(--color-text);"
            >
              Request to Book
            </button>
          </footer>
        </div>
      </div>
    <% end %>
    <!-- Signup Modal -->
    <%= if @show_modal do %>
      <div
        class="fixed inset-0 z-60 flex items-center justify-center p-4"
        style="background: rgba(0,0,0,0.5); backdrop-filter: blur(12px);"
        phx-click="close_modal"
      >
        <div
          class="glass-panel rounded-3xl p-8 max-w-sm w-full relative float-anim border shadow-2xl"
          phx-click=""
        >
          <button
            id="join-home-modal-back"
            type="button"
            phx-hook=".JoinHomeModalBack"
            aria-label="Go back"
            class="absolute top-4 right-4 w-8 h-8 rounded-full flex items-center justify-center opacity-40 hover:opacity-100 transition-opacity"
            style="color: var(--color-text)"
          >
            <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path
                stroke-linecap="round"
                stroke-linejoin="round"
                stroke-width="2"
                d="M6 18L18 6M6 6l12 12"
              />
            </svg>
          </button>
          <div class="text-center mb-6">
            <div
              class="w-12 h-12 rounded-full mx-auto mb-3 flex items-center justify-center border"
              style="border-color: color-mix(in srgb, var(--accent-1) 30%, transparent); background: color-mix(in srgb, var(--accent-1) 8%, transparent);"
            >
              <svg
                class="w-6 h-6"
                style="color: var(--accent-1)"
                fill="none"
                stroke="currentColor"
                viewBox="0 0 24 24"
              >
                <path
                  stroke-linecap="round"
                  stroke-linejoin="round"
                  stroke-width="2"
                  d="M13 10V3L4 14h7v7l9-11h-7z"
                />
              </svg>
            </div>

            <h2 class="text-2xl font-bold font-mono" style="color: var(--color-text)">
              {if @booking_request, do: "Continue booking", else: "Join HOME"}
            </h2>

            <p class="text-sm mt-1" style="color: var(--color-text-dim)">
              <%= if @booking_request do %>
                Create an account to continue requesting {@booking_request.unit_name} at {@booking_request.house_name}.
              <% else %>
                Create a free account to contact owners and save your favorite homes.
              <% end %>
            </p>
          </div>

          <div class="space-y-3">
            <a
              id="join-home-google-sign-in"
              href="/auth/google"
              class="w-full py-3 px-4 rounded-xl font-medium text-sm flex items-center justify-center gap-3 transition-all hover:scale-[1.02] active:scale-95 border"
              style="background: white; color: #333; border-color: #e5e5e5;"
            >
              <svg class="w-5 h-5" viewBox="0 0 24 24">
                <path
                  fill="#4285F4"
                  d="M22.56 12.25c0-.78-.07-1.53-.2-2.25H12v4.26h5.92c-.26 1.37-1.04 2.53-2.21 3.31v2.77h3.57c2.08-1.92 3.28-4.74 3.28-8.09z"
                /><path
                  fill="#34A853"
                  d="M12 23c2.97 0 5.46-.98 7.28-2.66l-3.57-2.77c-.98.66-2.23 1.06-3.71 1.06-2.86 0-5.29-1.93-6.16-4.53H2.18v2.84C3.99 20.53 7.7 23 12 23z"
                /><path
                  fill="#FBBC05"
                  d="M5.84 14.09c-.22-.66-.35-1.36-.35-2.09s.13-1.43.35-2.09V7.07H2.18C1.43 8.55 1 10.22 1 12s.43 3.45 1.18 4.93l2.85-2.22.81-.62z"
                /><path
                  fill="#EA4335"
                  d="M12 5.38c1.62 0 3.06.56 4.21 1.64l3.15-3.15C17.45 2.09 14.97 1 12 1 7.7 1 3.99 3.47 2.18 7.07l3.66 2.84c.87-2.6 3.3-4.53 6.16-4.53z"
                />
              </svg>
              Continue with Google
            </a>
            <button
              class="w-full py-3 px-4 rounded-xl font-medium text-sm flex items-center justify-center gap-3 transition-all hover:scale-[1.02] active:scale-95 text-white"
              style="background: #000;"
            >
              <svg class="w-5 h-5" fill="currentColor" viewBox="0 0 24 24">
                <path d="M17.05 20.28c-.98.95-2.05.88-3.08.4-1.09-.5-2.08-.48-3.24 0-1.44.62-2.2.44-3.06-.4C2.79 15.25 3.51 7.59 9.05 7.31c1.35.07 2.29.74 3.08.8 1.18-.24 2.31-.93 3.57-.84 1.51.12 2.65.72 3.4 1.8-3.12 1.87-2.38 5.98.22 7.13-.57 1.5-1.31 2.99-2.27 4.08zm-5.85-15.1c.07-1.04.88-2.15 1.95-2.58 1.04.15 2.01.9 2.25 2.48-1.15.13-2.24-.82-2.41-1.9h.21z" />
              </svg>
              Continue with Apple
            </button>
          </div>

          <p class="text-center text-xs mt-5 opacity-30" style="color: var(--color-text-dim)">
            Join 2,400 hunters. No email forms.
          </p>
        </div>
      </div>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".JoinHomeModalBack">
        export default {
          mounted() {
            this.el.addEventListener("click", event => {
              event.preventDefault()
              event.stopPropagation()

              const previousPage = document.referrer
              const canGoBack =
                window.history.length > 1 &&
                previousPage &&
                new URL(previousPage).origin === window.location.origin

              this.pushEvent("close_modal", {}, () => {
                if (canGoBack) window.history.back()
              })
            })
          }
        }
      </script>
    <% end %>
    <%= if @show_exit_confirmation do %>
      <div
        id="exit-app-confirmation"
        class="fixed inset-0 z-[120] flex items-center justify-center bg-slate-950/55 p-4 backdrop-blur-sm"
        phx-click="cancel_app_exit"
      >
        <div
          role="alertdialog"
          aria-modal="true"
          aria-labelledby="exit-app-title"
          class="glass-panel w-full max-w-sm rounded-3xl border p-6 shadow-2xl"
          phx-click=""
          style="color: var(--color-text)"
        >
          <div class="mb-4 flex h-12 w-12 items-center justify-center rounded-2xl bg-rose-500/10 text-rose-600">
            <svg
              xmlns="http://www.w3.org/2000/svg"
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              stroke-width="1.8"
              class="h-6 w-6"
              aria-hidden="true"
            >
              <path
                stroke-linecap="round"
                stroke-linejoin="round"
                d="M10 6H6a2 2 0 0 0-2 2v10a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-4M14 4h6m0 0v6m0-6L10 14"
              />
            </svg>
          </div>
          <h2 id="exit-app-title" class="text-lg font-bold">Close HOME?</h2>
          <p class="mt-2 text-sm leading-relaxed" style="color: var(--color-text-dim)">
            Do you want to close the app, or keep browsing?
          </p>
          <div class="mt-6 grid grid-cols-2 gap-3">
            <button
              id="cancel-exit-app"
              type="button"
              phx-click="cancel_app_exit"
              class="rounded-xl border px-4 py-3 text-sm font-semibold transition hover:bg-black/5"
              style="border-color: var(--glass-border)"
            >
              Cancel
            </button>
            <button
              id="confirm-exit-app"
              type="button"
              phx-click="leave_app"
              class="rounded-xl bg-slate-900 px-4 py-3 text-sm font-semibold text-white transition hover:bg-slate-800"
            >
              Close app
            </button>
          </div>
        </div>
      </div>
    <% end %>
    <!-- Main Scroll for viewing house detals -->
    <div
      id="cinematic-scroll"
      data-view-mode={@view_mode}
      class={[
        "h-[100dvh] w-full overflow-y-auto overscroll-y-auto scroll-smooth touch-pan-y relative z-10",
        @view_mode == :tiktok && "snap-y snap-mandatory"
      ]}
    >
      <!-- HERO -->
      <div
        class="house-section hero-section relative w-full overflow-hidden snap-start shrink-0 flex items-center justify-center"
        data-index="0"
      >
        <div class="absolute inset-0 pointer-events-none overflow-hidden">
          <div class="particle" style="left:10%;top:20%;animation-delay:0s"></div>

          <div class="particle" style="left:30%;top:60%;animation-delay:1.2s"></div>

          <div class="particle" style="left:70%;top:30%;animation-delay:2.5s"></div>

          <div class="particle" style="left:85%;top:70%;animation-delay:0.8s"></div>

          <div class="particle" style="left:50%;top:15%;animation-delay:3.1s"></div>
        </div>

        <div class="relative z-10 w-full max-w-5xl mx-auto px-6 flex flex-col items-center">
          <div class="hologram-frame w-full max-w-3xl aspect-video relative mb-8" id="hero-hologram">
            <div class="hologram-screen absolute inset-0 overflow-hidden rounded-2xl">
              <img
                src="https://images.unsplash.com/photo-1600596542815-ffad4c1539a9?w=1200&q=80"
                class="holo-slide active"
                alt=""
              />
              <img
                src="https://images.unsplash.com/photo-1512917774080-9991f1c4c750?w=1200&q=80"
                class="holo-slide"
                alt=""
              />
              <img
                src="https://images.unsplash.com/photo-1600585154340-be6161a56a0c?w=1200&q=80"
                class="holo-slide"
                alt=""
              />
              <img
                src="https://images.unsplash.com/photo-1600607687939-ce8a6c25118c?w=1200&q=80"
                class="holo-slide"
                alt=""
              />
              <div class="absolute inset-0 bg-linear-to-t from-black/70 via-transparent to-black/30">
              </div>

              <div class="hologram-scanline absolute inset-0 pointer-events-none"></div>
            </div>

            <div class="absolute inset-0 flex flex-col items-center justify-center text-center p-6 z-10">
              <div
                class="location-pill glass-panel px-3 py-1 rounded-full text-[10px] md:text-xs font-mono font-bold tracking-widest mb-4 flex items-center gap-2 border"
                style="color: var(--accent-1); border-color: color-mix(in srgb, var(--accent-1) 30%, transparent);"
              >
                <span
                  class="w-2 h-2 rounded-full animate-pulse"
                  style="background: var(--accent-1); box-shadow: 0 0 8px var(--accent-1)"
                >
                </span>
                DETECTED: NAIROBI, KENYA
              </div>

              <h1
                class="text-3xl md:text-6xl font-bold font-mono mb-3 leading-tight"
                style="color: var(--color-text); text-shadow: 0 0 40px color-mix(in srgb, var(--accent-1) 20%, transparent);"
              >
                In Nairobi,<br />we got you covered.
              </h1>

              <p
                class="text-sm md:text-lg font-mono tracking-wide"
                style="color: var(--color-text-dim)"
              >
                Rentals • Airbnb • Investment Properties
              </p>
            </div>

            <div
              class="absolute -inset-1 rounded-2xl pointer-events-none"
              style="background: linear-gradient(45deg, var(--accent-1), transparent, var(--accent-2)); opacity: 0.3; filter: blur(12px);"
            >
            </div>

            <div
              class="absolute inset-0 rounded-2xl border pointer-events-none"
              style="border-color: color-mix(in srgb, var(--accent-1) 20%, transparent);"
            >
            </div>
          </div>

          <div class="grid grid-cols-1 md:grid-cols-3 gap-4 w-full max-w-3xl mb-8">
            <div class="glass-panel rounded-xl p-4 flex items-start gap-3 hover:scale-[1.02] transition-transform cursor-default">
              <div
                class="feature-location-icon w-10 h-10 rounded-lg flex items-center justify-center shrink-0"
                style="background: color-mix(in srgb, var(--accent-1) 10%, transparent); color: var(--accent-1)"
              >
                <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                  <path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    stroke-width="1.5"
                    d="M17.657 16.657L13.414 20.9a1.998 1.998 0 01-2.827 0l-4.244-4.243a8 8 0 1111.314 0z"
                  /><path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    stroke-width="1.5"
                    d="M15 11a3 3 0 11-6 0 3 3 0 016 0z"
                  />
                </svg>
              </div>

              <div>
                <h3 class="text-sm font-bold font-mono mb-1" style="color: var(--color-text)">
                  Get easiy experience in house hunting
                </h3>

                <p class="text-xs leading-relaxed" style="color: var(--color-text-dim)">
                  Exact address released only after both parties agree.
                </p>
              </div>
            </div>

            <div class="glass-panel rounded-xl p-4 flex items-start gap-3 hover:scale-[1.02] transition-transform cursor-default">
              <div
                class="feature-verified-icon w-10 h-10 rounded-lg flex items-center justify-center shrink-0"
                style="background: color-mix(in srgb, var(--accent-2) 10%, transparent); color: var(--accent-2)"
              >
                <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                  <path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    stroke-width="1.5"
                    d="M9 12l2 2 4-4m6 2a9 9 0 11-18 0 9 9 0 0118 0z"
                  />
                </svg>
              </div>

              <div>
                <h3 class="text-sm font-bold font-mono mb-1" style="color: var(--color-text)">
                  Owner Verified
                </h3>

                <p class="text-xs leading-relaxed" style="color: var(--color-text-dim)">
                  Poster must accept your location request before reveal.
                </p>
              </div>
            </div>

            <div class="glass-panel rounded-xl p-4 flex items-start gap-3 hover:scale-[1.02] transition-transform cursor-default">
              <div
                class="w-10 h-10 rounded-lg flex items-center justify-center shrink-0"
                style="background: color-mix(in srgb, var(--accent-1) 10%, transparent); color: var(--accent-1)"
              >
                <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                  <path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    stroke-width="1.5"
                    d="M17 20h5v-2a3 3 0 00-5.356-1.857M17 20H7m10 0v-2c0-.656-.126-1.283-.356-1.857M7 20H2v-2a3 3 0 015.356-1.857M7 20v-2c0-.656.126-1.283.356-1.857m0 0a5.002 5.002 0 019.288 0M15 7a3 3 0 11-6 0 3 3 0 016 0z"
                  />
                </svg>
              </div>

              <div>
                <h3 class="text-sm font-bold font-mono mb-1" style="color: var(--color-text)">
                  Join the Community
                </h3>

                <p class="text-xs leading-relaxed" style="color: var(--color-text-dim)">
                  2,400+ members already hunting in your area.
                </p>
              </div>
            </div>
          </div>

          <div class="flex flex-col items-center gap-2 animate-bounce-slow">
            <span
              class="text-[10px] font-mono tracking-[0.2em] uppercase"
              style="color: var(--color-text-dim)"
            >
              Scroll to explore
            </span>
            <svg
              class="w-5 h-5"
              style="color: var(--accent-1)"
              fill="none"
              stroke="currentColor"
              viewBox="0 0 24 24"
            >
              <path
                stroke-linecap="round"
                stroke-linejoin="round"
                stroke-width="2"
                d="M19 14l-7 7m0 0l-7-7m7 7V3"
              />
            </svg>
          </div>
        </div>
      </div>
      <!-- HOUSE CARDS -->
      <%= if @view_mode == :feed do %>
        {render_small_cards(assigns)}
      <% else %>
        <%= for {house, index} <- Enum.with_index(@houses) do %>
          <% room_idx = Map.get(@active_carousel, house.id, 0) %> <% current_room =
            Enum.at(house.rooms, room_idx) %>
          <div
            class={[
              "house-section relative w-full overflow-hidden snap-start shrink-0",
              if(index >= 4, do: "opacity-25 pointer-events-none", else: "")
            ]}
            data-index={index + 1}
            data-house-id={house.id}
          >
            <!-- Blurred background from first room image -->
            <div class="absolute inset-0 z-0 overflow-hidden">
              <img
                src={List.first(house.rooms).image}
                alt=""
                class="w-full h-full object-cover bg-blur-rich"
                loading="lazy"
              />
              <div class="absolute inset-0 bg-linear-to-t from-black/80 via-black/30 to-black/50">
              </div>

              <div class="absolute inset-0 color-veil"></div>
            </div>

            <%= if index < 4 do %>
              <!-- Desktop: Split View -->
              <div class="absolute inset-x-0 top-[6.75rem] bottom-[5.25rem] z-10 hidden items-stretch justify-center gap-8 px-10 md:flex">
                <!-- Left: Carousel Card -->
                <div
                  id={"property-photo-gallery-desktop-#{house.id}"}
                  phx-hook="PropertyPhotoGallery"
                  data-house-id={house.id}
                  data-selected-index={room_idx}
                  data-photo-count={length(house.rooms)}
                  class="relative flex h-full w-[52%] max-w-3xl snap-x snap-mandatory touch-pan-x cursor-grab overflow-x-auto overscroll-x-contain rounded-3xl border shadow-2xl active:cursor-grabbing"
                  style="border-color: color-mix(in srgb, var(--accent-1) 15%, transparent); scrollbar-width: none; scroll-behavior: smooth;"
                >
                  <%= for room <- house.rooms do %>
                    <div class="relative h-full w-full shrink-0 snap-center">
                      <img src={room.image} alt={room.name} class="h-full w-full object-cover" />
                    </div>
                  <% end %>

                  <div class="absolute inset-0 bg-linear-to-t from-black/60 to-transparent"></div>

                  <button
                    id={"open-gallery-#{house.id}"}
                    phx-click="open_gallery"
                    phx-value-house={house.id}
                    class="absolute right-4 top-4 z-10 flex h-11 w-11 items-center justify-center rounded-full border transition hover:scale-105 active:scale-95"
                    style="background: rgba(0,0,0,0.24); border-color: rgba(255,255,255,0.25); color: white; backdrop-filter: blur(14px);"
                    aria-label="Open image gallery"
                  >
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
                        d="M3.75 3.75v4.5m0-4.5h4.5m-4.5 0L9 9M3.75 20.25v-4.5m0 4.5h4.5m-4.5 0L9 15M20.25 3.75h-4.5m4.5 0v4.5m0-4.5L15 9m5.25 11.25h-4.5m4.5 0v-4.5m0 4.5L15 15"
                      />
                    </svg>
                  </button>
                  <button
                    id={"like-property-desktop-#{house.id}"}
                    type="button"
                    phx-click="toggle_property_like"
                    phx-value-id={house.id}
                    aria-label={
                      if MapSet.member?(@liked_houses, house.id),
                        do: "Unlike property",
                        else: "Like property"
                    }
                    aria-pressed={MapSet.member?(@liked_houses, house.id)}
                    class="absolute right-4 top-16 z-10 flex h-11 w-11 items-center justify-center rounded-full transition hover:scale-110 active:scale-95 focus-visible:outline-2 focus-visible:outline-white"
                    style="filter: drop-shadow(0 2px 6px rgba(0,0,0,0.9));"
                  >
                    <svg
                      class={[
                        "h-6 w-6 transition-colors",
                        MapSet.member?(@liked_houses, house.id) && "fill-rose-500 text-rose-500",
                        !MapSet.member?(@liked_houses, house.id) && "text-white"
                      ]}
                      viewBox="0 0 24 24"
                      fill={
                        if MapSet.member?(@liked_houses, house.id), do: "currentColor", else: "none"
                      }
                      stroke="currentColor"
                      stroke-width="2.4"
                      stroke-linecap="round"
                      stroke-linejoin="round"
                      aria-hidden="true"
                    >
                      <path d="M20.8 4.6a5.5 5.5 0 0 0-7.8 0L12 5.7l-1.1-1.1a5.5 5.5 0 0 0-7.8 7.8l1.1 1.1L12 21l7.8-7.5 1.1-1.1a5.5 5.5 0 0 0-.1-7.8Z" />
                    </svg>
                  </button>
                  <button
                    id={"share-property-desktop-#{house.id}"}
                    type="button"
                    phx-click="toggle_share_menu"
                    phx-value-id={house.id}
                    aria-expanded={@share_house_id == house.id}
                    aria-label="Share property"
                    class="absolute right-4 top-28 z-10 flex h-11 w-11 items-center justify-center rounded-full text-white transition hover:scale-110 active:scale-95 focus-visible:outline-2 focus-visible:outline-white"
                    style="filter: drop-shadow(0 2px 6px rgba(0,0,0,0.9));"
                  >
                    <svg
                      class="h-6 w-6"
                      viewBox="0 0 24 24"
                      fill="none"
                      stroke="currentColor"
                      stroke-width="2.5"
                      stroke-linecap="round"
                      stroke-linejoin="round"
                      aria-hidden="true"
                    >
                      <path d="M5 19c0-5 4-9 9-9h5" />
                      <path d="m14 5 5 5-5 5" />
                    </svg>
                  </button>
                  <div
                    :if={@share_house_id == house.id}
                    id={"share-menu-desktop-#{house.id}"}
                    phx-hook="PropertyShare"
                    data-property-id={house.id}
                    data-property-title={house.address}
                    data-property-city={house.city}
                    data-active-tab={@active_tab}
                    class="absolute right-4 top-40 z-30 w-56 rounded-2xl border border-white/15 bg-slate-950/90 p-2 text-white shadow-2xl backdrop-blur-xl"
                  >
                    <button
                      type="button"
                      phx-click="close_share_menu"
                      aria-label="Close share menu"
                      class="absolute right-2 top-2 flex h-7 w-7 items-center justify-center rounded-lg text-white/70 transition hover:bg-white/10 hover:text-white"
                    >
                      <svg
                        class="h-4 w-4"
                        viewBox="0 0 24 24"
                        fill="none"
                        stroke="currentColor"
                        stroke-width="2"
                        stroke-linecap="round"
                        aria-hidden="true"
                      >
                        <path d="m6 6 12 12M18 6 6 18" />
                      </svg>
                    </button>
                    <p class="px-3 pb-1 pt-2 text-[10px] font-semibold uppercase tracking-wider text-white/55">
                      Share property
                    </p>
                    <button
                      id={"copy-property-link-desktop-#{house.id}"}
                      type="button"
                      data-share-action="copy"
                      class="flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-left text-sm transition hover:bg-white/10"
                    >
                      <svg
                        class="h-4 w-4"
                        viewBox="0 0 24 24"
                        fill="none"
                        stroke="currentColor"
                        stroke-width="1.8"
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        aria-hidden="true"
                      >
                        <rect x="8" y="8" width="13" height="13" rx="2" />
                        <path d="M16 8V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h3" />
                      </svg>
                      {if @copied_share_house_id == house.id, do: "Link copied", else: "Copy link"}
                    </button>
                    <button
                      id={"whatsapp-property-desktop-#{house.id}"}
                      type="button"
                      data-share-action="whatsapp"
                      class="flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-left text-sm transition hover:bg-white/10"
                    >
                      <svg
                        class="h-4 w-4"
                        viewBox="0 0 24 24"
                        fill="none"
                        stroke="currentColor"
                        stroke-width="1.8"
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        aria-hidden="true"
                      >
                        <path d="M20.5 11.5a8.5 8.5 0 0 1-12.6 7.4L3 20l1.2-4.6A8.5 8.5 0 1 1 20.5 11.5Z" />
                        <path d="M8 8.5c.4 2.3 2.1 4 4.4 4.7l1.3-1.1 2 .9c-.1 1.1-.9 2-2 2-3.4-.3-6.5-3.4-6.8-6.8 0-1.1.9-1.9 2-2l.9 2-1.8.3Z" />
                      </svg>
                      Share on WhatsApp
                    </button>
                    <button
                      id={"more-share-options-desktop-#{house.id}"}
                      type="button"
                      data-share-action="native"
                      class="flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-left text-sm transition hover:bg-white/10"
                    >
                      <svg
                        class="h-4 w-4"
                        viewBox="0 0 24 24"
                        fill="none"
                        stroke="currentColor"
                        stroke-width="1.8"
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        aria-hidden="true"
                      >
                        <circle cx="18" cy="5" r="3" />
                        <circle cx="6" cy="12" r="3" />
                        <circle cx="18" cy="19" r="3" />
                        <path d="m8.7 10.7 6.6-4.4m-6.6 7 6.6 4.4" />
                      </svg>
                      More sharing options
                    </button>
                  </div>
                  <!-- Dots -->
                  <div class="absolute bottom-4 left-1/2 -translate-x-1/2 flex gap-1.5">
                    <%= for {_room, ridx} <- Enum.with_index(house.rooms) do %>
                      <div
                        class={"w-1.5 h-1.5 rounded-full transition-all #{if ridx == room_idx, do: "w-4", else: ""}"}
                        style={"background: #{if ridx == room_idx, do: "var(--accent-1)", else: "rgba(255,255,255,0.3)"}"}
                      >
                      </div>
                    <% end %>
                  </div>
                  <!-- Room Badge -->
                  <div
                    id={"room-badge-desktop-#{house.id}-#{room_idx}"}
                    class="room-copy-enter absolute top-4 left-4 px-3 py-1 rounded-full text-[10px] font-bold font-mono uppercase tracking-wider border glass-panel"
                    style="color: var(--accent-1); border-color: color-mix(in srgb, var(--accent-1) 30%, transparent);"
                  >
                    {current_room.name}
                  </div>

                  <div
                    id={"room-note-desktop-#{house.id}-#{room_idx}"}
                    class="room-copy-enter absolute bottom-5 left-5 right-5 rounded-2xl border p-4 shadow-2xl note-overlay-card"
                  >
                    <p
                      class="mb-1 text-[10px] font-bold uppercase tracking-widest"
                      style="color: var(--accent-1)"
                    >
                      {current_room.name}
                    </p>

                    <p class="text-sm leading-relaxed" style="color: white">{current_room.note}</p>
                  </div>
                </div>
                <!-- Right: Details Panel -->
                <div class="flex h-full min-h-0 w-[34%] max-w-md flex-col justify-start glass-panel rounded-3xl p-6 pointer-events-auto">
                  <div class="mb-4">
                    <div>
                      <h2
                        class="text-3xl font-bold font-mono leading-tight"
                        style="color: var(--color-text)"
                      >
                        {house.address}
                      </h2>

                      <p class="text-sm mt-1 font-mono" style="color: var(--color-text-dim)">
                        {house.city}
                      </p>
                    </div>
                  </div>

                  <div
                    class="mb-3 flex items-center justify-between text-xs font-mono"
                    style="color: var(--color-text-dim)"
                  >
                    <span>{house.unit_count} units</span>
                  </div>

                  {render_unit_cards(%{
                    house_id: house.id,
                    units: house.units,
                    available_unit_count: house.available_unit_count,
                    compact: false
                  })}

                  <div
                    class="mt-auto flex gap-3 border-t pt-4"
                    style="border-color: var(--glass-border)"
                  >
                    <button
                      phx-click="open_modal"
                      class="flex-1 py-3 rounded-xl font-semibold text-sm border transition-all hover:scale-[1.02] active:scale-95 flex items-center justify-center gap-2"
                      style="border-color: color-mix(in srgb, var(--accent-1) 40%, transparent); color: var(--accent-1);"
                    >
                      <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          stroke-width="2"
                          d="M8 12h.01M12 12h.01M16 12h.01M21 12c0 4.418-4.03 8-9 8a9.863 9.863 0 01-4.255-.949L3 20l1.395-3.72C3.512 15.042 3 13.574 3 12c0-4.418 4.03-8 9-8s9 3.582 9 8z"
                        />
                      </svg>
                      Message Owner
                    </button>
                    <button
                      phx-click="open_modal"
                      class="flex-1 py-3 rounded-xl font-semibold text-sm text-white transition-all hover:scale-[1.02] active:scale-95 flex items-center justify-center gap-2 shadow-lg"
                      style="background: linear-gradient(135deg, var(--accent-1), var(--accent-2));"
                    >
                      <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          stroke-width="2"
                          d="M5 5a2 2 0 012-2h10a2 2 0 012 2v16l-7-3.5L5 21V5z"
                        />
                      </svg>
                      Save to Board
                    </button>
                  </div>
                </div>
              </div>
              <!-- Mobile: Stacked Card -->
              <div class="tiktok-mobile-frame pointer-events-none md:hidden">
                <div class="tiktok-mobile-panel glass-panel flex h-full w-full flex-col overflow-y-auto overscroll-y-auto touch-pan-y rounded-3xl pointer-events-auto">
                  <%!-- Carousel --%>
                  <div
                    id={"property-photo-gallery-mobile-#{house.id}"}
                    phx-hook="PropertyPhotoGallery"
                    data-house-id={house.id}
                    data-selected-index={room_idx}
                    data-photo-count={length(house.rooms)}
                    class="relative flex min-h-72 flex-[1_1_auto] snap-x snap-mandatory touch-pan-x cursor-grab overflow-x-auto overscroll-x-contain active:cursor-grabbing"
                    style="scrollbar-width: none; scroll-behavior: smooth;"
                  >
                    <%= for room <- house.rooms do %>
                      <div class="relative h-full w-full shrink-0 snap-center">
                        <img src={room.image} alt={room.name} class="h-full w-full object-cover" />
                      </div>
                    <% end %>

                    <div class="absolute inset-0 bg-linear-to-t from-black/60 to-transparent"></div>

                    <button
                      id={"open-gallery-mobile-#{house.id}"}
                      phx-click="open_gallery"
                      phx-value-house={house.id}
                      class="absolute right-3 top-3 z-10 flex h-9 w-9 items-center justify-center rounded-full border transition active:scale-95"
                      style="background: rgba(0,0,0,0.24); border-color: rgba(255,255,255,0.25); color: white; backdrop-filter: blur(14px);"
                      aria-label="Open image gallery"
                    >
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
                          d="M3.75 3.75v4.5m0-4.5h4.5m-4.5 0L9 9M3.75 20.25v-4.5m0 4.5h4.5m-4.5 0L9 15M20.25 3.75h-4.5m4.5 0v4.5m0-4.5L15 9m5.25 11.25h-4.5m4.5 0v-4.5m0 4.5L15 15"
                        />
                      </svg>
                    </button>
                    <button
                      id={"like-property-mobile-#{house.id}"}
                      type="button"
                      phx-click="toggle_property_like"
                      phx-value-id={house.id}
                      aria-label={
                        if MapSet.member?(@liked_houses, house.id),
                          do: "Unlike property",
                          else: "Like property"
                      }
                      aria-pressed={MapSet.member?(@liked_houses, house.id)}
                      class="absolute right-3 top-14 z-10 flex h-9 w-9 items-center justify-center rounded-full transition hover:scale-110 active:scale-95 focus-visible:outline-2 focus-visible:outline-white"
                      style="filter: drop-shadow(0 2px 6px rgba(0,0,0,0.9));"
                    >
                      <svg
                        class={[
                          "h-6 w-6 transition-colors",
                          MapSet.member?(@liked_houses, house.id) && "fill-rose-500 text-rose-500",
                          !MapSet.member?(@liked_houses, house.id) && "text-white"
                        ]}
                        viewBox="0 0 24 24"
                        fill={
                          if MapSet.member?(@liked_houses, house.id), do: "currentColor", else: "none"
                        }
                        stroke="currentColor"
                        stroke-width="2.4"
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        aria-hidden="true"
                      >
                        <path d="M20.8 4.6a5.5 5.5 0 0 0-7.8 0L12 5.7l-1.1-1.1a5.5 5.5 0 0 0-7.8 7.8l1.1 1.1L12 21l7.8-7.5 1.1-1.1a5.5 5.5 0 0 0-.1-7.8Z" />
                      </svg>
                    </button>
                    <button
                      id={"share-property-mobile-#{house.id}"}
                      type="button"
                      phx-click="toggle_share_menu"
                      phx-value-id={house.id}
                      aria-expanded={@share_house_id == house.id}
                      aria-label="Share property"
                      class="absolute right-3 top-24 z-10 flex h-9 w-9 items-center justify-center rounded-full text-white transition hover:scale-110 active:scale-95 focus-visible:outline-2 focus-visible:outline-white"
                      style="filter: drop-shadow(0 2px 6px rgba(0,0,0,0.9));"
                    >
                      <svg
                        class="h-5 w-5"
                        viewBox="0 0 24 24"
                        fill="none"
                        stroke="currentColor"
                        stroke-width="2.5"
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        aria-hidden="true"
                      >
                        <path d="M5 19c0-5 4-9 9-9h5" />
                        <path d="m14 5 5 5-5 5" />
                      </svg>
                    </button>
                    <div
                      :if={@share_house_id == house.id}
                      id={"share-menu-mobile-#{house.id}"}
                      phx-hook="PropertyShare"
                      data-property-id={house.id}
                      data-property-title={house.address}
                      data-property-city={house.city}
                      data-active-tab={@active_tab}
                      class="absolute right-3 top-36 z-30 w-56 rounded-2xl border border-white/15 bg-slate-950/90 p-2 text-white shadow-2xl backdrop-blur-xl"
                    >
                      <button
                        type="button"
                        phx-click="close_share_menu"
                        aria-label="Close share menu"
                        class="absolute right-2 top-2 flex h-7 w-7 items-center justify-center rounded-lg text-white/70 transition hover:bg-white/10 hover:text-white"
                      >
                        <svg
                          class="h-4 w-4"
                          viewBox="0 0 24 24"
                          fill="none"
                          stroke="currentColor"
                          stroke-width="2"
                          stroke-linecap="round"
                          aria-hidden="true"
                        >
                          <path d="m6 6 12 12M18 6 6 18" />
                        </svg>
                      </button>
                      <p class="px-3 pb-1 pt-2 text-[10px] font-semibold uppercase tracking-wider text-white/55">
                        Share property
                      </p>
                      <button
                        id={"copy-property-link-mobile-#{house.id}"}
                        type="button"
                        data-share-action="copy"
                        class="flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-left text-sm transition hover:bg-white/10"
                      >
                        <svg
                          class="h-4 w-4"
                          viewBox="0 0 24 24"
                          fill="none"
                          stroke="currentColor"
                          stroke-width="1.8"
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          aria-hidden="true"
                        >
                          <rect x="8" y="8" width="13" height="13" rx="2" />
                          <path d="M16 8V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h3" />
                        </svg>
                        {if @copied_share_house_id == house.id, do: "Link copied", else: "Copy link"}
                      </button>
                      <button
                        id={"whatsapp-property-mobile-#{house.id}"}
                        type="button"
                        data-share-action="whatsapp"
                        class="flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-left text-sm transition hover:bg-white/10"
                      >
                        <svg
                          class="h-4 w-4"
                          viewBox="0 0 24 24"
                          fill="none"
                          stroke="currentColor"
                          stroke-width="1.8"
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          aria-hidden="true"
                        >
                          <path d="M20.5 11.5a8.5 8.5 0 0 1-12.6 7.4L3 20l1.2-4.6A8.5 8.5 0 1 1 20.5 11.5Z" />
                          <path d="M8 8.5c.4 2.3 2.1 4 4.4 4.7l1.3-1.1 2 .9c-.1 1.1-.9 2-2 2-3.4-.3-6.5-3.4-6.8-6.8 0-1.1.9-1.9 2-2l.9 2-1.8.3Z" />
                        </svg>
                        Share on WhatsApp
                      </button>
                      <button
                        id={"more-share-options-mobile-#{house.id}"}
                        type="button"
                        data-share-action="native"
                        class="flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-left text-sm transition hover:bg-white/10"
                      >
                        <svg
                          class="h-4 w-4"
                          viewBox="0 0 24 24"
                          fill="none"
                          stroke="currentColor"
                          stroke-width="1.8"
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          aria-hidden="true"
                        >
                          <circle cx="18" cy="5" r="3" />
                          <circle cx="6" cy="12" r="3" />
                          <circle cx="18" cy="19" r="3" />
                          <path d="m8.7 10.7 6.6-4.4m-6.6 7 6.6 4.4" />
                        </svg>
                        More sharing options
                      </button>
                    </div>
                    <div class="absolute bottom-3 left-1/2 -translate-x-1/2 flex gap-1.5">
                      <%= for {_room, ridx} <- Enum.with_index(house.rooms) do %>
                        <div
                          class={"w-1.5 h-1.5 rounded-full transition-all #{if ridx == room_idx, do: "w-4", else: ""}"}
                          style={"background: #{if ridx == room_idx, do: "var(--accent-1)", else: "rgba(255,255,255,0.3)"}"}
                        >
                        </div>
                      <% end %>
                    </div>

                    <div
                      id={"room-badge-mobile-#{house.id}-#{room_idx}"}
                      class="room-copy-enter absolute top-3 left-3 px-2.5 py-0.5 rounded-full text-[9px] font-bold font-mono uppercase tracking-wider border glass-panel"
                      style="color: var(--accent-1); border-color: color-mix(in srgb, var(--accent-1) 30%, transparent);"
                    >
                      {current_room.name}
                    </div>

                    <div
                      id={"room-note-mobile-#{house.id}-#{room_idx}"}
                      class="room-copy-enter absolute bottom-8 left-3 right-3 rounded-2xl border p-3 shadow-2xl note-overlay-card"
                    >
                      <p
                        class="mb-1 text-[9px] font-bold uppercase tracking-widest"
                        style="color: var(--accent-1)"
                      >
                        {current_room.name}
                      </p>

                      <p class="text-xs leading-relaxed" style="color: white">{current_room.note}</p>
                    </div>
                  </div>
                  <!-- Info -->
                  <div class="shrink-0 p-4">
                    <div class="mb-3">
                      <div>
                        <h2
                          class="text-lg font-bold font-mono leading-tight"
                          style="color: var(--color-text)"
                        >
                          {house.address}
                        </h2>

                        <p class="text-xs mt-0.5 font-mono" style="color: var(--color-text-dim)">
                          {house.city}
                        </p>
                      </div>
                    </div>

                    <div
                      class="mb-2 flex items-center justify-between text-[10px] font-mono"
                      style="color: var(--color-text-dim)"
                    >
                      <span>{house.unit_count} units</span>
                    </div>

                    {render_unit_cards(%{
                      house_id: house.id,
                      units: house.units,
                      available_unit_count: house.available_unit_count,
                      compact: true
                    })}

                    <div class="flex gap-2">
                      <button
                        phx-click="open_modal"
                        class="flex-1 py-2.5 rounded-xl font-semibold text-xs border transition-all active:scale-95 flex items-center justify-center gap-1.5"
                        style="border-color: color-mix(in srgb, var(--accent-1) 40%, transparent); color: var(--accent-1);"
                      >
                        <svg class="w-3.5 h-3.5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                          <path
                            stroke-linecap="round"
                            stroke-linejoin="round"
                            stroke-width="2"
                            d="M8 12h.01M12 12h.01M16 12h.01M21 12c0 4.418-4.03 8-9 8a9.863 9.863 0 01-4.255-.949L3 20l1.395-3.72C3.512 15.042 3 13.574 3 12c0-4.418 4.03-8 9-8s9 3.582 9 8z"
                          />
                        </svg>
                        Message
                      </button>
                      <button
                        phx-click="open_modal"
                        class="flex-1 py-2.5 rounded-xl font-semibold text-xs text-white transition-all active:scale-95 flex items-center justify-center gap-1.5 shadow-lg"
                        style="background: linear-gradient(135deg, var(--accent-1), var(--accent-2));"
                      >
                        <svg class="w-3.5 h-3.5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                          <path
                            stroke-linecap="round"
                            stroke-linejoin="round"
                            stroke-width="2"
                            d="M5 5a2 2 0 012-2h10a2 2 0 012 2v16l-7-3.5L5 21V5z"
                          />
                        </svg>
                        Save
                      </button>
                    </div>
                  </div>
                </div>
              </div>
            <% end %>

            <%= if index == 4 do %>
              <div class="absolute inset-0 z-30 flex items-center justify-center p-6 paywall-slide">
                <div
                  class="absolute inset-0 backdrop-blur-xl"
                  style="background: color-mix(in srgb, var(--color-bg) 60%, transparent);"
                >
                </div>

                <div class="relative glass-panel rounded-3xl p-8 md:p-10 max-w-md w-full text-center border shadow-2xl float-anim">
                  <div
                    class="w-16 h-16 rounded-full mx-auto mb-5 flex items-center justify-center border"
                    style="border-color: color-mix(in srgb, var(--accent-1) 30%, transparent); background: color-mix(in srgb, var(--accent-1) 8%, transparent); box-shadow: 0 0 20px color-mix(in srgb, var(--accent-1) 15%, transparent);"
                  >
                    <svg
                      class="w-8 h-8"
                      style="color: var(--accent-1)"
                      fill="none"
                      stroke="currentColor"
                      viewBox="0 0 24 24"
                    >
                      <path
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        stroke-width="1.5"
                        d="M12 15v2m-6 4h12a2 2 0 002-2v-6a2 2 0 00-2-2H6a2 2 0 00-2 2v6a2 2 0 002 2zm10-10V7a4 4 0 00-8 0v4h8z"
                      />
                    </svg>
                  </div>

                  <h3
                    class="text-2xl md:text-3xl font-bold font-mono mb-2"
                    style="color: var(--color-text)"
                  >
                    12 more homes hidden
                  </h3>

                  <p
                    class="text-sm md:text-base mb-8 leading-relaxed"
                    style="color: var(--color-text-dim)"
                  >
                    Create a free account to contact owners directly and save your favorite properties.
                  </p>

                  <button
                    phx-click="open_modal"
                    class="w-full py-4 rounded-xl font-bold text-sm md:text-base text-white transition-all hover:scale-[1.02] active:scale-95"
                    style="background: linear-gradient(135deg, var(--accent-1), var(--accent-2)); box-shadow: 0 0 25px color-mix(in srgb, var(--accent-1) 20%, transparent);"
                  >
                    Unlock Full Access — 10 sec signup
                  </button>
                  <p class="text-xs mt-4 opacity-30" style="color: var(--color-text-dim)">
                    No credit card required
                  </p>
                </div>
              </div>
            <% end %>

            <%= if index > 4 do %>
              <div class="absolute inset-0 z-20 flex items-center justify-center">
                <span
                  class="text-sm font-mono font-bold tracking-[0.3em] opacity-20 border border-current px-4 py-2 rounded-lg"
                  style="color: var(--color-text)"
                >
                  ENCRYPTED
                </span>
              </div>
            <% end %>
          </div>
        <% end %>
      <% end %>
    </div>

    <style>
      .house-finder {
        --color-bg: #f0f4fb;
        --color-grid: rgba(35,75,150,0.055);
        --color-text: #111827;
        --color-text-dim: #56647a;
        --accent-1: #2459d3;
        --accent-2: #df4f91;
        --glass-bg: rgba(255,255,255,0.68);
        --glass-bg-strong: rgba(255,255,255,0.84);
        --glass-border: rgba(65,91,140,0.19);
        position: fixed;
        inset: 0;
        font-family: ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
        background: var(--color-bg);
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
        background: var(--color-bg);
      }
      .grid-bg {
        background-image:
          linear-gradient(var(--color-grid) 1px, transparent 1px),
          linear-gradient(90deg, var(--color-grid) 1px, transparent 1px);
        background-size: 60px 60px;
      }
      .house-finder.dark-theme .grid-bg {
        background-image: radial-gradient(var(--color-grid) 1px, transparent 1px);
        background-size: 14px 14px;
      }
      .scanlines::after {
        content: "";
        position: absolute;
        inset: 0;
        background: repeating-linear-gradient(0deg, transparent, transparent 2px, rgba(0,0,0,0.2) 2px, rgba(0,0,0,0.2) 4px);
        pointer-events: none;
      }
      .glass-panel {
        background: var(--glass-bg);
        backdrop-filter: blur(20px);
        -webkit-backdrop-filter: blur(20px);
        border: 1px solid var(--glass-border);
        box-shadow: 0 8px 32px 0 rgba(0,0,0,0.12);
      }
      .house-finder:not(.dark-theme) .glass-panel {
        box-shadow: 0 18px 48px rgba(34,56,99,0.13), inset 0 1px 0 rgba(255,255,255,0.88);
      }
      .dark-theme .glass-panel {
        box-shadow: 0 8px 32px 0 rgba(0,0,0,0.35), inset 0 1px 0 rgba(255,255,255,0.04);
      }
      .note-overlay-card {
        background: linear-gradient(135deg, rgba(0,0,0,0.62), rgba(0,0,0,0.36));
        border-color: rgba(255,255,255,0.16);
        backdrop-filter: blur(18px) saturate(145%);
        -webkit-backdrop-filter: blur(18px) saturate(145%);
      }
      .house-section {
        height: 100dvh;
        width: 100%;
        scroll-snap-align: start;
        flex-shrink: 0;
        position: relative;
      }
      .tiktok-mobile-frame {
        position: absolute;
        top: max(6.75rem, calc(env(safe-area-inset-top) + 6.75rem));
        bottom: calc(
          max(1rem, env(safe-area-inset-bottom)) + clamp(3rem, 9vw, 3.5rem) +
            clamp(0.375rem, 1.8vw, 0.5rem) + clamp(0.375rem, 1.8vw, 0.5rem) + 1rem
        );
        left: 50%;
        z-index: 10;
        box-sizing: border-box;
        width: min(92vw, 24rem);
        padding: 0.75rem 0 0;
        transform: translateX(-50%);
      }
      .tiktok-mobile-panel {
        min-width: 0;
      }
      .property-bottom-nav {
        bottom: max(1rem, env(safe-area-inset-bottom));
        width: min(92vw, 24rem);
        gap: clamp(0.125rem, 1vw, 0.25rem);
        padding: clamp(0.375rem, 1.8vw, 0.5rem);
      }
      .property-bottom-nav .bottom-nav-item {
        min-width: 0;
        min-height: clamp(3rem, 9vw, 3.5rem);
        gap: clamp(0.125rem, 1vw, 0.25rem);
        padding: clamp(0.375rem, 1.4vw, 0.5rem) clamp(0.375rem, 2vw, 0.75rem);
        border-radius: 1rem;
        font-size: clamp(0.625rem, 2.6vw, 0.75rem);
        line-height: 1;
      }
      .property-bottom-nav svg {
        width: clamp(1.125rem, 5vw, 1.375rem);
        height: clamp(1.125rem, 5vw, 1.375rem);
        flex-shrink: 0;
      }
      .property-bottom-nav span {
        font-size: inherit;
        line-height: 1;
        white-space: nowrap;
      }
      .top-tab-active {
        background: color-mix(in srgb, var(--accent-1) 15%, transparent);
        color: var(--accent-1);
        box-shadow: 0 0 15px color-mix(in srgb, var(--accent-1) 20%, transparent), inset 0 1px 0 rgba(255,255,255,0.1);
        border: 1px solid color-mix(in srgb, var(--accent-1) 30%, transparent);
      }
      .top-tab-inactive {
        color: var(--color-text-dim);
        border: 1px solid transparent;
      }
      .house-finder.dark-theme .top-tab-inactive {
        color: #ffffff;
      }
      .house-finder.dark-theme .top-tab-active {
        background: color-mix(in srgb, var(--accent-1) 28%, transparent);
        color: #ffffff;
        border-color: color-mix(in srgb, var(--accent-1) 55%, transparent);
        box-shadow: 0 0 15px color-mix(in srgb, var(--accent-1) 22%, transparent), inset 0 1px 0 rgba(255,255,255,0.12);
      }
      .house-finder.dark-theme .feature-location-icon {
        background-color: rgba(0,240,255,0.1) !important;
        color: #00f0ff !important;
      }
      .house-finder.dark-theme .feature-verified-icon {
        background-color: rgba(188,19,254,0.1) !important;
        color: #bc13fe !important;
      }
      .top-tab-inactive:hover {
        background: color-mix(in srgb, var(--color-text) 5%, transparent);
        color: var(--color-text);
      }
      .bottom-nav-glass {
        background: var(--glass-bg);
        backdrop-filter: blur(24px) saturate(180%);
        -webkit-backdrop-filter: blur(24px) saturate(180%);
        border: 1px solid var(--glass-border);
      }
      .bottom-nav-item {
        color: color-mix(in srgb, var(--color-text) 82%, var(--accent-1));
        transition: all 0.2s ease;
      }
      .bottom-nav-item[style*="--accent-1"] {
        color: var(--accent-1);
      }
      .bottom-nav-icon {
        border-radius: 9999px;
        filter: drop-shadow(0 0 8px color-mix(in srgb, currentColor 35%, transparent));
        stroke-width: 2.2;
      }
      .bottom-nav-item:active {
        transform: scale(0.92);
      }
      .bg-blur-rich {
        filter: blur(8px) saturate(1.4) brightness(0.7);
        transform: scale(1.15);
      }
      .color-veil {
        background: linear-gradient(135deg, color-mix(in srgb, var(--accent-1) 8%, transparent) 0%, transparent 50%, color-mix(in srgb, var(--accent-2) 8%, transparent) 100%);
        mix-blend-mode: overlay;
      }
      .dark-theme .color-veil {
        background: linear-gradient(135deg, color-mix(in srgb, var(--accent-1) 12%, transparent) 0%, transparent 50%, color-mix(in srgb, var(--accent-2) 12%, transparent) 100%);
      }
      .hologram-frame {
        transform-style: preserve-3d;
      }
      .hologram-screen {
        background: rgba(0,0,0,0.3);
      }
      .hologram-scanline {
        background: repeating-linear-gradient(0deg, transparent, transparent 3px, rgba(0,240,255,0.03) 3px, rgba(0,240,255,0.03) 6px);
        animation: scanline-move 8s linear infinite;
      }
      .holo-slide {
        position: absolute;
        inset: 0;
        width: 100%;
        height: 100%;
        object-fit: cover;
        opacity: 0;
        transition: opacity 1.2s ease-in-out, transform 8s ease-out;
        transform: scale(1);
      }
      .holo-slide.active {
        opacity: 1;
        transform: scale(1.08);
      }
      .location-pill {
        animation: fade-up 0.8s ease-out 0.3s both;
      }
      .particle {
        position: absolute;
        width: 3px;
        height: 3px;
        border-radius: 50%;
        background: var(--accent-1);
        opacity: 0;
        animation: particle-rise 4s ease-in-out infinite;
        box-shadow: 0 0 6px var(--accent-1);
      }
      @keyframes scanline-move {
        0% { background-position: 0 0; }
        100% { background-position: 0 100px; }
      }
      @keyframes fade-up {
        from { opacity: 0; transform: translateY(15px); }
        to { opacity: 1; transform: translateY(0); }
      }
      @keyframes particle-rise {
        0% { opacity: 0; transform: translateY(0) scale(0); }
        20% { opacity: 0.6; }
        80% { opacity: 0.6; }
        100% { opacity: 0; transform: translateY(-120px) scale(1); }
      }
      @keyframes bounce-slow {
        0%, 100% { transform: translateY(0); }
        50% { transform: translateY(8px); }
      }
      .animate-bounce-slow {
        animation: bounce-slow 2.5s ease-in-out infinite;
      }
      @keyframes shimmer-soft {
        0%, 100% { opacity: 0.25; }
        50% { opacity: 0.65; text-shadow: 0 0 8px color-mix(in srgb, var(--accent-1) 25%, transparent); }
      }
      .shimmer-text {
        animation: shimmer-soft 4s ease-in-out infinite;
      }
      @keyframes float {
        0%, 100% { transform: translateY(0px); }
        50% { transform: translateY(-8px); }
      }
      .float-anim {
        animation: float 5s ease-in-out infinite;
      }
      @keyframes slideUp {
        from { transform: translateY(40px); opacity: 0; }
        to { transform: translateY(0); opacity: 1; }
      }
      .paywall-slide {
        animation: slideUp 0.7s cubic-bezier(0.16, 1, 0.3, 1) forwards;
      }
      @keyframes room-copy-enter {
        from { opacity: 0; transform: translateY(10px); }
        to { opacity: 1; transform: translateY(0); }
      }
      .room-copy-enter {
        animation: room-copy-enter 350ms ease-out both;
      }
      .house-finder button[class*="bg-pink"],
      .house-finder button[class*="bg-rose"],
      .house-finder button[class*="bg-fuchsia"],
      .house-finder button[class*="bg-purple"],
      .house-finder button[style*="linear-gradient"]:not(#book-unit-button) {
        background: #111111 !important;
        background-image: none !important;
        color: #ffffff !important;
        border-color: #111111 !important;
        box-shadow: none !important;
      }
      .house-finder.dark-theme button[class*="bg-pink"],
      .house-finder.dark-theme button[class*="bg-rose"],
      .house-finder.dark-theme button[class*="bg-fuchsia"],
      .house-finder.dark-theme button[class*="bg-purple"],
      .house-finder.dark-theme button[style*="linear-gradient"]:not(#book-unit-button) {
        background: #172433 !important;
        background-image: none !important;
        color: #f2f6fb !important;
        border-color: #38536d !important;
        box-shadow: none !important;
      }
    </style>
    """
  end
end
