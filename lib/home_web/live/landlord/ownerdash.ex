defmodule HomeWeb.Ownerdash do
  use HomeWeb, :live_view

  @impl true
  def mount(_params, _session, socket) do
    current_scope =
      case socket.assigns[:current_scope] do
        %Home.Accounts.Scope{} = scope -> scope
        _ -> nil
      end

    current_user =
      case current_scope do
        %{user: %{names: _} = user} -> user
        _ -> socket.assigns[:current_user]
      end

    properties =
      if current_scope do
        current_scope
        |> Home.Properties.list_properties()
        |> Enum.map(&dashboard_property/1)
      else
        []
      end

    selected_property_id =
      case properties do
        [first | _] -> first.id
        [] -> nil
      end

    viewer_analytics = [
      %{
        id: "v-1",
        visitor: "Jane Wanjiru",
        property: "Green Valley Apartments",
        unit: "Unit A2",
        time_spent: "6m 45s",
        visits: 4,
        last_seen: "12 mins ago",
        status: "High Intent"
      },
      %{
        id: "v-2",
        visitor: "David Ochieng",
        property: "Sunset Villas",
        unit: "Villa 02",
        time_spent: "7m 02s",
        visits: 3,
        last_seen: "1 hour ago",
        status: "Requested Tour"
      },
      %{
        id: "v-3",
        visitor: "Amina Mohamed",
        property: "Green Valley Apartments",
        unit: "Unit A2",
        time_spent: "5m 18s",
        visits: 2,
        last_seen: "3 hours ago",
        status: "Browsing"
      },
      %{
        id: "v-4",
        visitor: "Brian Kiprop",
        property: "Royal Residency",
        unit: "Penthouse 1",
        time_spent: "9m 40s",
        visits: 5,
        last_seen: "Yesterday",
        status: "Waitlist"
      }
    ]

    {:ok,
     socket
     |> assign(
       active_tab: "overview",
       theme: "dark",
       search_query: "",
       mobile_menu_open: false,
       properties: properties,
       selected_property_id: selected_property_id,
       viewer_analytics: viewer_analytics,
       show_add_choice_modal: false,
       add_mode: nil,
       editing_unit: nil,
       viewing_unit_inquiries: nil,
       viewing_unit_image: nil,
       recommending_to: nil,
       current_user: current_user,
       staged_property_images: [],
       property_form: %{},
       photo_notes: %{},
       cover_meta: %{},
       unit_form: %{},
       recommendation_message: ""
     )
     |> allow_upload(:cover_image,
       accept: ~w(.jpg .jpeg .png .webp),
       max_entries: 1,
       auto_upload: true,
       max_file_size: 8_000_000
     )
     |> allow_upload(:property_images,
       accept: ~w(.jpg .jpeg .png .webp),
       max_entries: 4,
       auto_upload: true,
       max_file_size: 8_000_000,
       progress: &handle_property_image_progress/3
     )
     |> assign(:unit_form, %{})
     |> assign(:staged_unit_images, [])
     |> allow_upload(:unit_images,
       accept: ~w(.jpg .jpeg .png .webp),
       max_entries: 6,
       max_file_size: 8_000_000,
       auto_upload: true,
       progress: &handle_unit_image_progress/3
     )}
  end

  ## for handling image uploads progress for properties
  defp handle_property_image_progress(:property_images, entry, socket) do
    if entry.done? do
      uploaded =
        consume_uploaded_entry(socket, entry, fn %{path: path} ->
          case Home.Cloudinary.upload(path, "home/properties/gallery") do
            {:ok, url} -> {:ok, {:ok, url}}
            {:error, reason} -> {:ok, {:error, reason}}
          end
        end)

      case uploaded do
        {:ok, url} ->
          new_item = %{
            "id" => entry.ref,
            "client_name" => entry.client_name,
            "image_url" => url,
            "label" => "",
            "note" => ""
          }

          staged = (socket.assigns[:staged_property_images] || []) ++ [new_item]
          {:noreply, assign(socket, :staged_property_images, staged)}

        {:error, reason} ->
          {:noreply, put_flash(socket, :error, "Photo upload failed: #{inspect(reason)}")}
      end
    else
      {:noreply, socket}
    end
  end

  ## for handling image progress for units
  @impl true
  defp handle_unit_image_progress(:unit_images, entry, socket) do
    if entry.done? do
      uploaded =
        consume_uploaded_entry(socket, entry, fn %{path: path} ->
          case Home.Cloudinary.upload(path, "home/units") do
            {:ok, url} -> {:ok, {:ok, url}}
            {:error, reason} -> {:ok, {:error, reason}}
          end
        end)

      case uploaded do
        {:ok, url} ->
          new_item = %{
            ref: entry.ref,
            url: url,
            label: "Living Area",
            note: ""
          }

          case socket.assigns.viewing_unit_image do
            %{property_id: property_id, unit_id: unit_id} ->
              if length(socket.assigns.viewing_unit_image.images) < 6 do
                position =
                  case socket.assigns.viewing_unit_image.images do
                    [] -> 0
                    images -> Enum.max_by(images, & &1.position).position + 1
                  end

                attrs = %{
                  "image_url" => url,
                  "label" => new_item.label,
                  "note" => new_item.note,
                  "position" => position
                }

                case Home.Properties.create_unit_image(
                       socket.assigns.current_scope,
                       property_id,
                       unit_id,
                       attrs
                     ) do
                  {:ok, image} ->
                    {:noreply,
                     socket
                     |> refresh_image_manager(property_id, unit_id)
                     |> update(:viewing_unit_image, fn manager ->
                       %{
                         manager
                         | selected_image_id: image.id,
                           images: selected_image_first(manager.images, image.id)
                       }
                     end)
                     |> put_flash(:info, "Photo added to the unit.")}

                  {:error, %Ecto.Changeset{} = changeset} ->
                    {:noreply,
                     put_flash(
                       socket,
                       :error,
                       "Could not save unit photo: #{format_changeset_error(changeset)}"
                     )}

                  {:error, reason} ->
                    {:noreply,
                     put_flash(socket, :error, "Could not save unit photo: #{inspect(reason)}")}
                end
              else
                {:noreply, put_flash(socket, :error, "A unit can have up to 6 photos.")}
              end

            _ ->
              {:noreply, update(socket, :staged_unit_images, &(&1 ++ [new_item]))}
          end

        {:error, reason} ->
          {:noreply, put_flash(socket, :error, "Unit photo upload failed: #{inspect(reason)}")}
      end
    else
      {:noreply, socket}
    end
  end

  def handle_event("update_unit_photo_meta", %{"index" => idx_str} = params, socket) do
    idx = String.to_integer(idx_str)

    updated =
      case params["field"] do
        "label" ->
          List.update_at(
            socket.assigns.staged_unit_images,
            idx,
            &Map.put(&1, :label, params["value"])
          )

        "note" ->
          List.update_at(
            socket.assigns.staged_unit_images,
            idx,
            &Map.put(&1, :note, params["value"])
          )

        _ ->
          socket.assigns.staged_unit_images
      end

    {:noreply, assign(socket, :staged_unit_images, updated)}
  end

  def handle_event("remove_staged_unit_image", %{"index" => idx_str}, socket) do
    idx = String.to_integer(idx_str)
    {:noreply, update(socket, :staged_unit_images, &List.delete_at(&1, idx))}
  end

  ## for changing unit add mode dependign on the unti type
  @impl true
  defp default_unit_purpose(nil), do: "rent"

  defp default_unit_purpose(prop) do
    cond do
      prop.is_airbnb -> "airbnb"
      prop.is_rent -> "rent"
      prop.is_buy -> "buy"
      true -> "rent"
    end
  end

  ## for validating the purpose of the property
  @impl true
  def handle_event("validate_unit", %{"unit" => params}, socket) do
    {:noreply, assign(socket, :unit_form, params)}
  end

  @impl true
  defp current_user_first_name(%{names: names}) when is_binary(names) do
    names
    |> String.trim()
    |> String.split(~r/\s+/, trim: true)
    |> List.first()
    |> case do
      nil -> "Guest"
      "" -> "Guest"
      first -> String.capitalize(first)
    end
  end

  defp current_user_first_name(%{email: email}) when is_binary(email) and email != "" do
    email
    |> String.split("@")
    |> List.first()
    |> String.capitalize()
  end

  defp current_user_first_name(_), do: "Guest"

  ## for validating properties inputs
  @impl true
  def handle_event("validate_property", params, socket) do
    property_form = Map.merge(socket.assigns[:property_form] || %{}, params["property"] || %{})
    cover_meta = Map.merge(socket.assigns[:cover_meta] || %{}, params["cover_meta"] || %{})
    photo_meta = params["photo_meta"] || %{}

    staged_property_images =
      Enum.map(socket.assigns[:staged_property_images] || [], fn img ->
        case Map.get(photo_meta, img["id"]) do
          nil ->
            img

          meta ->
            img
            |> Map.put("label", meta["label"] || "")
            |> Map.put("note", meta["note"] || "")
        end
      end)

    {:noreply,
     assign(socket,
       property_form: property_form,
       cover_meta: cover_meta,
       staged_property_images: staged_property_images
     )}
  end

  @impl true
  def handle_event("cancel_cover_upload", %{"ref" => ref}, socket) do
    {:noreply,
     socket
     |> cancel_upload(:cover_image, ref)
     |> assign(:cover_meta, %{})}
  end

  @impl true
  def handle_event("cancel_property_upload", %{"ref" => ref}, socket) do
    photo_notes = Map.delete(socket.assigns[:photo_notes], ref)

    {:noreply,
     socket
     |> cancel_upload(:property_images, ref)
     |> assign(:photo_notes, photo_notes)}
  end

  # Navigation & Responsive Drawer
  @impl true
  def handle_event("switch_tab", %{"tab" => tab}, socket) do
    {:noreply, assign(socket, active_tab: tab, mobile_menu_open: false)}
  end

  @impl true
  def handle_event("toggle_mobile_menu", _params, socket) do
    {:noreply, assign(socket, mobile_menu_open: !socket.assigns.mobile_menu_open)}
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
  def handle_event("search", %{"q" => q}, socket) do
    {:noreply, assign(socket, search_query: q)}
  end

  @impl true
  def handle_event("select_property", %{"id" => id}, socket) do
    case Enum.find(socket.assigns.properties, &(to_string(&1.id) == id)) do
      nil ->
        {:noreply, put_flash(socket, :error, "Selected property could not be found.")}

      property ->
        {:noreply,
         assign(socket,
           selected_property_id: property.id,
           active_tab: "properties",
           mobile_menu_open: false
         )}
    end
  end

  # Prominent Add Button -> Choice Confirmation Flow
  @impl true
  def handle_event("open_add_modal", _params, socket) do
    {:noreply,
     assign(socket, show_add_choice_modal: true, add_mode: nil, mobile_menu_open: false)}
  end

  @impl true
  def handle_event("choose_add_mode", %{"mode" => mode}, socket) do
    {:noreply, assign(socket, add_mode: mode)}
  end

  @impl true
  def handle_event("close_modals", _params, socket) do
    {:noreply,
     assign(socket,
       show_add_choice_modal: false,
       add_mode: nil,
       editing_unit: nil,
       viewing_unit_inquiries: nil,
       viewing_unit_image: nil,
       recommending_to: nil,
       mobile_menu_open: false
     )}
  end

  # Save Property (Supports Draft or Publish)
  @impl true
  def handle_event("save_property", params, socket) do
    scope = socket.assigns.current_scope
    action = params["action"] || "draft"

    prop_params =
      socket.assigns.property_form
      |> Map.merge(params["property"] || %{})
      |> Map.put("action", action)

    cover_meta = Map.merge(socket.assigns.cover_meta, params["cover_meta"] || %{})

    photo_notes =
      Enum.reduce(params["photo_meta"] || %{}, socket.assigns.photo_notes, fn {ref, meta}, acc ->
        Map.put(acc, ref, meta)
      end)

    case consume_property_uploads(socket, cover_meta, photo_notes) do
      {:ok, images_attrs} ->
        case Home.Properties.create_property_with_images(scope, prop_params, images_attrs) do
          {:ok, property} ->
            properties = [property | socket.assigns.properties]
            open_unit_modal? = action == "publish"

            flash_msg =
              if open_unit_modal? do
                "Property created as Pending Units. Add at least one unit to take it live!"
              else
                "Property saved as Draft."
              end

            {:noreply,
             socket
             |> assign(
               properties: properties,
               selected_property_id: property.id,
               active_tab: "properties",
               show_add_choice_modal: open_unit_modal?,
               add_mode: if(open_unit_modal?, do: "unit", else: nil),
               property_form: %{},
               cover_meta: %{},
               photo_notes: %{}
             )
             |> put_flash(:info, flash_msg)}

          {:error, %Ecto.Changeset{} = changeset} ->
            {:noreply,
             socket
             |> assign(:property_form, prop_params)
             |> put_flash(:error, format_changeset_error(changeset))}
        end

      {:error, reason} ->
        {:noreply,
         socket
         |> assign(:property_form, prop_params)
         |> put_flash(:error, "Image upload failed: #{inspect(reason)}")}
    end
  end

  defp consume_property_uploads(socket, cover_meta, photo_notes) do
    cover_result =
      consume_uploaded_entries(socket, :cover_image, fn %{path: path}, _entry ->
        case Home.Cloudinary.upload(path, "home/properties/covers") do
          {:ok, url} ->
            {:ok,
             %{
               "image_url" => url,
               "is_cover" => true,
               "label" => blank_to_nil(cover_meta["label"]),
               "note" => blank_to_nil(cover_meta["note"])
             }}

          {:error, reason} ->
            {:ok, {:upload_error, reason}}
        end
      end)

    extra_result =
      consume_uploaded_entries(socket, :property_images, fn %{path: path}, entry ->
        meta = Map.get(photo_notes, entry.ref, %{})

        case Home.Cloudinary.upload(path, "home/properties/gallery") do
          {:ok, url} ->
            {:ok,
             %{
               "image_url" => url,
               "is_cover" => false,
               "label" => blank_to_nil(meta["label"]),
               "note" => blank_to_nil(meta["note"])
             }}

          {:error, reason} ->
            {:ok, {:upload_error, reason}}
        end
      end)

    all_entries = cover_result ++ extra_result

    case Enum.find(all_entries, &match?({:upload_error, _}, &1)) do
      {:upload_error, reason} -> {:error, reason}
      nil -> {:ok, all_entries}
    end
  end

  defp blank_to_nil(nil), do: nil

  defp blank_to_nil(val) when is_binary(val) do
    case String.trim(val) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp blank_to_nil(val), do: val

  defp format_changeset_error(%Ecto.Changeset{} = changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Regex.replace(~r"%{(\w+)}", msg, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
    |> Enum.map_join(", ", fn {field, errors} -> "#{field} #{Enum.join(errors, ", ")}" end)
  end

  ## this enforces the landlord to atleast post one unit in order for the unit to go live
  @impl true
  def handle_event("resume_or_publish_draft", %{"id" => prop_id}, socket) do
    scope = socket.assigns.current_scope
    prop = Enum.find(socket.assigns.properties, &(to_string(&1.id) == prop_id))
    units = if prop, do: prop.units || [], else: []

    cond do
      is_nil(prop) ->
        {:noreply, put_flash(socket, :error, "Property not found.")}

      units == [] ->
        {:noreply,
         socket
         |> assign(
           selected_property_id: prop.id,
           active_tab: "properties",
           show_add_choice_modal: true,
           add_mode: "unit"
         )
         |> put_flash(
           :error,
           "Add at least one unit to #{prop.title} before this property can go live."
         )}

      true ->
        case Home.Properties.publish_property(scope, prop) do
          {:ok, updated_prop} ->
            updated_list =
              Enum.map(socket.assigns.properties, fn p ->
                if p.id == prop.id, do: updated_prop, else: p
              end)

            {:noreply,
             socket
             |> assign(properties: updated_list)
             |> put_flash(:info, "#{updated_prop.title} is now #{updated_prop.listing_status}!")}

          {:error, _reason} ->
            {:noreply, put_flash(socket, :error, "Could not publish property.")}
        end
    end
  end

  # Add Unit Under Existing Property
  @impl true
  def handle_event(
        "save_new_unit",
        %{"unit" => unit_params} = params,
        socket
      ) do
    prop_id = unit_params["property_id"]

    property =
      Enum.find(socket.assigns.properties, &(to_string(&1.id) == prop_id))

    if property do
      scope = socket.assigns.current_scope

      unit_images =
        socket.assigns.staged_unit_images
        |> Enum.with_index()
        |> Enum.map(fn {image, index} ->
          %{
            "image_url" => image.url,
            "label" => Map.get(params, "unit_photo_label_#{index}", image.label),
            "note" => Map.get(params, "unit_photo_note_#{index}", image.note),
            "position" => index
          }
        end)

      attrs = Map.put(unit_params, "unit_images", unit_images)

      case Home.Properties.create_unit(scope, property, attrs) do
        {:ok, _unit} ->
          properties =
            scope
            |> Home.Properties.list_properties()
            |> Enum.map(&dashboard_property/1)

          {:noreply,
           socket
           |> assign(
             properties: properties,
             selected_property_id: property.id,
             active_tab: "properties",
             show_add_choice_modal: false,
             add_mode: nil,
             unit_form: %{},
             staged_unit_images: []
           )
           |> put_flash(:info, "Unit added to property.")}

        {:error, %Ecto.Changeset{} = changeset} ->
          {:noreply,
           socket
           |> assign(:unit_form, unit_params)
           |> put_flash(:error, "Could not save unit: #{format_changeset_error(changeset)}")}

        {:error, reason} ->
          {:noreply,
           socket
           |> assign(:unit_form, unit_params)
           |> put_flash(:error, "Could not save unit: #{inspect(reason)}")}
      end
    else
      {:noreply,
       socket
       |> assign(:unit_form, unit_params)
       |> put_flash(:error, "Select a property you own before adding a unit.")}
    end
  end

  # Unit Actions: Occupied, Vacant, Available, Unavailable, Archive, Edit, Inquiries
  @impl true
  def handle_event(
        "set_unit_status",
        %{"prop_id" => prop_id, "unit_id" => unit_id, "status" => status},
        socket
      ) do
    property =
      Enum.find(socket.assigns.properties, &(to_string(&1.id) == prop_id))

    unit =
      property && Enum.find(property.units, &(to_string(&1.id) == unit_id))

    if property && unit && status in ["occupied", "available", "vacant", "unavailable"] do
      unit_record =
        Home.Properties.get_unit!(socket.assigns.current_scope, property, unit.id)

      attrs =
        if status == "unavailable" do
          %{"status" => status}
        else
          %{"status" => status, "unavailable_until" => nil}
        end

      case Home.Properties.update_unit(
             socket.assigns.current_scope,
             property,
             unit_record,
             attrs
           ) do
        {:ok, _unit} ->
          {:noreply,
           socket
           |> refresh_dashboard_properties(property.id)
           |> put_flash(:info, "Unit status updated.")}

        {:error, %Ecto.Changeset{} = changeset} ->
          {:noreply,
           put_flash(
             socket,
             :error,
             "Could not update unit status: #{format_changeset_error(changeset)}"
           )}

        {:error, reason} ->
          {:noreply,
           put_flash(socket, :error, "Could not update unit status: #{inspect(reason)}")}
      end
    else
      {:noreply, put_flash(socket, :error, "Unit status could not be updated.")}
    end
  end

  @impl true
  def handle_event("archive_unit", %{"prop_id" => prop_id, "unit_id" => unit_id}, socket) do
    updated_props =
      Enum.map(socket.assigns.properties, fn p ->
        if p.id == prop_id do
          units =
            Enum.map(p.units, fn u ->
              if u.id == unit_id, do: %{u | archived: true}, else: u
            end)

          %{p | units: units, occupancy_status: compute_prop_occupancy(units)}
        else
          p
        end
      end)

    {:noreply,
     socket
     |> assign(properties: updated_props)
     |> put_flash(:info, "Unit archived.")}
  end

  ## remove the staged properties that are already uploaded
  @impl true
  def handle_event("remove_staged_property_image", %{"id" => img_id}, socket) do
    staged =
      Enum.reject(socket.assigns[:staged_property_images] || [], fn img ->
        img["id"] == img_id
      end)

    {:noreply, assign(socket, :staged_property_images, staged)}
  end

  @impl true
  def handle_event("open_edit_unit", %{"prop_id" => prop_id, "unit_id" => unit_id}, socket) do
    property =
      Enum.find(socket.assigns.properties, &(to_string(&1.id) == prop_id))

    unit =
      property && Enum.find(property.units, &(to_string(&1.id) == unit_id))

    if property && unit do
      unit_record =
        Home.Properties.get_unit!(socket.assigns.current_scope, property, unit.id)

      {:noreply, assign(socket, editing_unit: %{prop_id: property.id, unit: unit_record})}
    else
      {:noreply, put_flash(socket, :error, "Unit could not be found.")}
    end
  end

  @impl true
  def handle_event(
        "update_unit_details",
        %{"prop_id" => prop_id, "unit_id" => unit_id, "unit" => unit_attrs},
        socket
      ) do
    property =
      Enum.find(socket.assigns.properties, &(to_string(&1.id) == prop_id))

    unit =
      property && Enum.find(property.units, &(to_string(&1.id) == unit_id))

    if property && unit do
      unit_record =
        Home.Properties.get_unit!(socket.assigns.current_scope, property, unit.id)

      unit_attrs =
        if unit_attrs["status"] == "unavailable" do
          unit_attrs
        else
          Map.put(unit_attrs, "unavailable_until", nil)
        end

      case Home.Properties.update_unit(
             socket.assigns.current_scope,
             property,
             unit_record,
             unit_attrs
           ) do
        {:ok, _unit} ->
          {:noreply,
           socket
           |> refresh_dashboard_properties(property.id)
           |> assign(:editing_unit, nil)
           |> put_flash(:info, "Unit updated.")}

        {:error, %Ecto.Changeset{} = changeset} ->
          {:noreply,
           socket
           |> assign(:editing_unit, %{prop_id: property.id, unit: unit_record})
           |> put_flash(:error, "Could not update unit: #{format_changeset_error(changeset)}")}

        {:error, reason} ->
          {:noreply, put_flash(socket, :error, "Could not update unit: #{inspect(reason)}")}
      end
    else
      {:noreply, put_flash(socket, :error, "Unit could not be found.")}
    end
  end

  @impl true
  def handle_event("open_unit_inquiries", %{"prop_id" => prop_id, "unit_id" => unit_id}, socket) do
    prop = Enum.find(socket.assigns.properties, &(&1.id == prop_id))
    unit = Enum.find(prop.units, &(&1.id == unit_id))
    {:noreply, assign(socket, viewing_unit_inquiries: %{property_name: prop.name, unit: unit})}
  end

  @impl true
  def handle_event(
        "open_unit_image",
        %{"prop_id" => prop_id, "unit_id" => unit_id, "image_index" => image_index},
        socket
      ) do
    with {index, ""} when index >= 0 <- Integer.parse(image_index),
         property <- Enum.find(socket.assigns.properties, &(to_string(&1.id) == prop_id)),
         %{} = unit <- property && Enum.find(property.units, &(to_string(&1.id) == unit_id)),
         %{} = image <- Enum.at(unit.images, index) do
      {:noreply,
       assign(socket, :viewing_unit_image, %{
         property_id: property.id,
         unit_id: unit.id,
         unit_name: unit.name,
         images: selected_image_first(unit.images, image.id),
         selected_image_id: image.id,
         editing: false
       })}
    else
      _ -> {:noreply, put_flash(socket, :error, "Unit photo could not be found.")}
    end
  end

  @impl true
  def handle_event("validate_unit_image_upload", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_event("edit_unit_image", _params, socket) do
    {:noreply, update(socket, :viewing_unit_image, &Map.put(&1, :editing, true))}
  end

  @impl true
  def handle_event("cancel_unit_image_edit", _params, socket) do
    {:noreply, update(socket, :viewing_unit_image, &Map.put(&1, :editing, false))}
  end

  @impl true
  def handle_event("select_unit_image", %{"image_id" => image_id}, socket) do
    manager = socket.assigns.viewing_unit_image
    image = Enum.find(manager.images, &(to_string(&1.id) == image_id))

    if image do
      {:noreply,
       update(socket, :viewing_unit_image, fn manager ->
         %{
           manager
           | images: selected_image_first(manager.images, image.id),
             selected_image_id: image.id
         }
       end)}
    else
      {:noreply, put_flash(socket, :error, "Unit photo could not be found.")}
    end
  end

  @impl true
  def handle_event(
        "save_unit_image_meta",
        %{
          "property_id" => property_id,
          "unit_id" => unit_id,
          "image_id" => image_id,
          "label" => label,
          "note" => note
        },
        socket
      ) do
    case Home.Properties.update_unit_image(
           socket.assigns.current_scope,
           property_id,
           unit_id,
           image_id,
           %{"label" => label, "note" => note}
         ) do
      {:ok, _image} ->
        {:noreply,
         socket
         |> refresh_image_manager(property_id, unit_id)
         |> update(:viewing_unit_image, &Map.put(&1, :editing, false))
         |> put_flash(:info, "Photo details saved.")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "Could not save photo details: #{format_changeset_error(changeset)}"
         )}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Could not save photo details: #{inspect(reason)}")}
    end
  end

  @impl true
  def handle_event(
        "delete_unit_image",
        %{"property_id" => property_id, "unit_id" => unit_id, "image_id" => image_id},
        socket
      ) do
    case Home.Properties.delete_unit_image(
           socket.assigns.current_scope,
           property_id,
           unit_id,
           image_id
         ) do
      {:ok, _image} ->
        {:noreply,
         socket
         |> refresh_image_manager(property_id, unit_id)
         |> put_flash(:info, "Photo removed from the unit.")}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Could not remove photo: #{inspect(reason)}")}
    end
  end

  @impl true
  def handle_event(
        "open_recommend_modal",
        %{"visitor" => visitor, "unit" => unit, "property" => prop},
        socket
      ) do
    default_msg =
      "Hi #{visitor}, I noticed you spent some time checking out #{unit} at #{prop}. Would you like to schedule a private viewing or receive floor plans?"

    {:noreply,
     assign(socket,
       recommending_to: %{visitor: visitor, unit: unit, property: prop},
       recommendation_message: default_msg
     )}
  end

  @impl true
  def handle_event("send_recommendation", %{"message" => _msg}, socket) do
    visitor = socket.assigns.recommending_to.visitor

    {:noreply,
     socket
     |> assign(recommending_to: nil)
     |> put_flash(:info, "Personalized recommendation & inquiry sent to #{visitor}!")}
  end

  # Helpers
  defp refresh_dashboard_properties(socket, selected_property_id) do
    properties =
      socket.assigns.current_scope
      |> Home.Properties.list_properties()
      |> Enum.map(&dashboard_property/1)

    assign(socket, properties: properties, selected_property_id: selected_property_id)
  end

  defp refresh_image_manager(socket, property_id, unit_id) do
    socket = refresh_dashboard_properties(socket, socket.assigns.selected_property_id)

    property = Enum.find(socket.assigns.properties, &(to_string(&1.id) == to_string(property_id)))
    unit = property && Enum.find(property.units, &(to_string(&1.id) == to_string(unit_id)))

    if unit do
      manager = socket.assigns.viewing_unit_image

      selected_image_id =
        if Enum.any?(unit.images, &(&1.id == manager.selected_image_id)) do
          manager.selected_image_id
        else
          case unit.images do
            [image | _] -> image.id
            [] -> nil
          end
        end

      assign(socket, :viewing_unit_image, %{
        manager
        | unit_name: unit.name,
          images: selected_image_first(unit.images, selected_image_id),
          selected_image_id: selected_image_id
      })
    else
      assign(socket, :viewing_unit_image, nil)
    end
  end

  defp selected_image_first(images, image_id) do
    case Enum.split_with(images, &(&1.id == image_id)) do
      {[selected_image], remaining_images} -> [selected_image | remaining_images]
      _ -> images
    end
  end

  defp dashboard_property(%Home.Properties.Property{} = property) do
    units = Enum.map(property.units || [], &dashboard_unit/1)
    %{property | units: units}
  end

  defp dashboard_unit(unit) do
    rent =
      case unit.purpose do
        "airbnb" -> unit.night_price || unit.day_price || 0
        "buy" -> unit.sale_price || 0
        _ -> unit.monthly_price || 0
      end

    %{
      id: unit.id,
      name: unit.name,
      type: unit.purpose,
      rent: rent,
      night_price: unit.night_price,
      day_price: unit.day_price,
      monthly_price: unit.monthly_price,
      sale_price: unit.sale_price,
      notes: unit.notes,
      unavailable_until: unit.unavailable_until,
      images:
        Enum.map(unit.unit_images, fn image ->
          %{
            id: image.id,
            url: image.image_url,
            label: image.label,
            note: image.note,
            position: image.position
          }
        end),
      image_count: length(unit.unit_images),
      status: String.downcase(unit.status || "available"),
      views: 0,
      avg_time: "0m 00s",
      inquiries: 0,
      archived: false
    }
  end

  defp compute_prop_occupancy(units) do
    active_units = Enum.reject(units, & &1.archived)

    if active_units != [] and Enum.all?(active_units, &(&1.status == "occupied")) do
      "Fully Occupied"
    else
      "Available Units"
    end
  end

  defp dashboard_metrics(properties) do
    active_units =
      properties
      |> Enum.flat_map(& &1.units)
      |> Enum.reject(& &1.archived)

    total = length(active_units)
    occupied = Enum.count(active_units, &(&1.status == "occupied"))
    vacant = Enum.count(active_units, &(&1.status in ["vacant", "available"]))

    earnings =
      active_units |> Enum.filter(&(&1.status == "occupied")) |> Enum.map(& &1.rent) |> Enum.sum()

    occupancy_rate = if total > 0, do: round(occupied / total * 100), else: 0

    %{
      total: total,
      occupied: occupied,
      vacant: vacant,
      earnings: earnings,
      occupancy_rate: occupancy_rate
    }
  end

  defp format_ksh(amount) when amount >= 1000 do
    "KSh #{div(amount, 1000)}K"
  end

  defp format_ksh(amount), do: "KSh #{amount}"

  defp format_unit_price(nil), do: "Not set"
  defp format_unit_price(amount), do: "KSh #{amount}"

  defp unit_type_label("airbnb"), do: "Airbnb"
  defp unit_type_label("buy"), do: "For sale"
  defp unit_type_label(_), do: "Rental"

  defp status_badge_style("occupied"),
    do:
      "background: rgba(16, 185, 129, 0.16); color: #34d399; border: 1px solid rgba(52, 211, 153, 0.35);"

  defp status_badge_style("available"),
    do:
      "background: rgba(59, 130, 246, 0.16); color: #60a5fa; border: 1px solid rgba(96, 165, 250, 0.35);"

  defp status_badge_style("vacant"),
    do:
      "background: rgba(245, 158, 11, 0.16); color: #fbbf24; border: 1px solid rgba(251, 191, 36, 0.35);"

  defp status_badge_style("unavailable"),
    do:
      "background: rgba(239, 68, 68, 0.16); color: #f87171; border: 1px solid rgba(248, 113, 113, 0.35);"

  @impl true
  def render(assigns) do
    metrics = dashboard_metrics(assigns.properties)

    selected_prop =
      Enum.find(assigns.properties, &(&1.id == assigns.selected_property_id)) ||
        List.first(assigns.properties)

    is_dark = assigns.theme == "dark"

    bg_main = if is_dark, do: "#090e1a", else: "#e9edf4"

    bg_sidebar = if is_dark, do: "#0d1322", else: "#ffffff"

    bg_card = if is_dark, do: "#11192c", else: "#ffffff"

    kpi_glass = if is_dark, do: "rgba(15,23,42,0.74)", else: "rgba(255,255,255,0.7)"
    kpi_glass_border = if is_dark, do: "rgba(255,255,255,0.46)", else: "rgba(255,255,255,0.92)"
    hero_fade = if is_dark, do: "rgba(9,14,26,0.92)", else: "rgba(233,237,244,0.04)"
    border_col = if is_dark, do: "rgba(255,255,255,0.08)", else: "rgba(15,23,42,0.09)"
    text_primary = if is_dark, do: "#f8fafc", else: "#0f172a"
    text_muted = if is_dark, do: "#94a3b8", else: "#64748b"
    header_text = if is_dark, do: "#ffffff", else: "#0f172a"

    header_glass =
      if is_dark,
        do: "linear-gradient(135deg, rgba(15,23,42,0.52), rgba(15,23,42,0.28))",
        else: "rgba(255,255,255,0.48)"

    header_border = if is_dark, do: "transparent", else: "rgba(15,23,42,0.12)"

    header_shadow =
      if is_dark, do: "0 10px 32px rgba(2,6,23,0.16)", else: "0 10px 28px rgba(15,23,42,0.12)"

    header_input_background = if is_dark, do: "rgba(15,23,42,0.72)", else: "rgba(255,255,255,0.9)"
    header_input_border = if is_dark, do: "rgba(255,255,255,0.15)", else: "rgba(15,23,42,0.14)"
    header_action_text = if is_dark, do: "#fde047", else: "#854d0e"

    hero_overlay =
      if is_dark do
        "linear-gradient(110deg, rgba(11,18,36,0.68) 0%, rgba(17,27,54,0.42) 55%, rgba(11,18,36,0.28) 100%)"
      else
        "linear-gradient(110deg, rgba(11,18,36,0.04) 0%, rgba(17,27,54,0.02) 55%, rgba(11,18,36,0) 100%)"
      end

    header_title_shadow = "0 2px 18px rgba(2,6,23,0.55)"

    modal_label_style =
      "display: block; font-size: 12px; color: #{text_muted}; margin-bottom: 5px;"

    modal_input_style =
      "width: 100%; padding: 10px 12px; border-radius: 10px; border: 1px solid #{border_col}; background: #{bg_main}; color: #{text_primary}; color-scheme: #{if is_dark, do: "dark", else: "light"};"

    sidebar_active_style =
      if is_dark do
        "display: flex; align-items: center; gap: 12px; padding: 12px 14px; border-radius: 12px; border: 1px solid rgba(234,179,8,0.4); background: linear-gradient(90deg, rgba(234,179,8,0.38) 0%, rgba(180,120,16,0.18) 100%); color: #fff; text-align: left; cursor: pointer;"
      else
        "display: flex; align-items: center; gap: 12px; padding: 12px 14px; border-radius: 12px; border: 1px solid rgba(202,138,4,0.28); background: linear-gradient(90deg, rgba(234,179,8,0.22) 0%, rgba(234,179,8,0.08) 100%); color: #854d0e; text-align: left; cursor: pointer;"
      end

    assigns =
      assigns
      |> assign(:metrics, metrics)
      |> assign(:selected_prop, selected_prop)
      |> assign(:bg_main, bg_main)
      |> assign(:bg_sidebar, bg_sidebar)
      |> assign(:bg_card, bg_card)
      |> assign(:kpi_glass, kpi_glass)
      |> assign(:kpi_glass_border, kpi_glass_border)
      |> assign(:hero_fade, hero_fade)
      |> assign(:border_col, border_col)
      |> assign(:text_primary, text_primary)
      |> assign(:text_muted, text_muted)
      |> assign(:header_text, header_text)
      |> assign(:header_glass, header_glass)
      |> assign(:header_border, header_border)
      |> assign(:header_shadow, header_shadow)
      |> assign(:header_input_background, header_input_background)
      |> assign(:header_input_border, header_input_border)
      |> assign(:header_action_text, header_action_text)
      |> assign(:hero_overlay, hero_overlay)
      |> assign(:header_title_shadow, header_title_shadow)
      |> assign(:modal_label_style, modal_label_style)
      |> assign(:modal_input_style, modal_input_style)
      |> assign(:sidebar_active_style, sidebar_active_style)

    ~H"""
    <div
      id="landlord-dashboard"
      phx-hook="HouseFinder"
      class="od-shell"
      style={"--od-kpi-glass: #{@kpi_glass}; --od-kpi-glass-border: #{@kpi_glass_border}; --od-kpi-muted: #{@text_muted}; --od-text-primary: #{@text_primary}; --od-text-muted: #{@text_muted}; --od-border: #{@border_col}; --od-card: #{@bg_card}; --od-header-glass: #{@header_glass}; --od-header-border: #{@header_border}; --od-header-shadow: #{@header_shadow}; min-height: 100vh; display: flex; background: #{@bg_main}; color: #{@text_primary}; font-family: 'Inter', -apple-system, BlinkMacSystemFont, sans-serif; overflow-x: hidden;"}
    >
      <!-- RESPONSIVE CSS FOR DESKTOP, TABLET & MOBILE -->
      <style>
        .od-shell * { box-sizing: border-box; }
        .od-sidebar { width: 260px; flex-shrink: 0; display: flex; flex-direction: column; justify-content: space-between; padding: 24px 16px; transition: transform 0.25s ease; }
        .od-mobile-topbar { display: none; }
        .od-mobile-bottom-nav { display: none; }
        .od-desktop-search {
          display: flex;
          position: relative;
          z-index: 1;
          padding: 10px 12px;
          border-radius: 18px;
          border: 1px solid var(--od-header-border);
          background: var(--od-header-glass);
          backdrop-filter: blur(16px) saturate(140%);
          -webkit-backdrop-filter: blur(16px) saturate(140%);
          box-shadow: var(--od-header-shadow);
        }
        .od-kpi-grid {
          display: flex;
          gap: 16px;
          overflow-x: auto;
          padding: 10px 10px 18px;
          scroll-snap-type: x mandatory;
          scroll-snap-stop: always;
          scroll-behavior: smooth;
          scroll-padding-inline: 10px;
          -webkit-overflow-scrolling: touch;
          overscroll-behavior-x: contain;
          scrollbar-width: none;
        }
        .od-kpi-grid::-webkit-scrollbar { display: none; }
        .od-kpi-card {
          --kpi-accent: #eab308;
          display: flex;
          flex: 0 0 clamp(260px, 25vw, 320px);
          flex-direction: column;
          justify-content: space-between;
          min-height: 178px;
          padding: 22px;
          border: 1px solid var(--od-kpi-glass-border);
          border-radius: 22px;
          background: var(--od-kpi-glass);
          backdrop-filter: blur(20px) saturate(145%);
          -webkit-backdrop-filter: blur(20px) saturate(145%);
          box-shadow: 0 16px 38px rgba(2,6,23,0.2), inset 0 1px rgba(255,255,255,0.24);
          scroll-snap-align: start;
          scroll-snap-stop: always;
        }
        .od-kpi-card-total { --kpi-accent: #60a5fa; }
        .od-kpi-card-occupied { --kpi-accent: #34d399; }
        .od-kpi-card-vacant { --kpi-accent: #fbbf24; }
        .od-kpi-card-income { --kpi-accent: #c084fc; }
        .od-kpi-card-heading { display: flex; align-items: center; gap: 10px; }
        .od-kpi-icon {
          display: flex;
          width: 40px;
          height: 40px;
          flex: 0 0 40px;
          align-items: center;
          justify-content: center;
          border: 1px solid color-mix(in srgb, var(--kpi-accent) 44%, transparent);
          border-radius: 14px;
          background: color-mix(in srgb, var(--kpi-accent) 18%, transparent);
          font-size: 17px;
        }
        .od-kpi-label { color: var(--od-kpi-muted); font-size: 13px; font-weight: 600; }
        .od-kpi-value { color: inherit; font-size: 34px; font-weight: 800; line-height: 1.1; }
        .od-kpi-caption { margin-top: 6px; color: var(--od-kpi-muted); font-size: 12px; }
        .od-analytics-grid { display: grid; grid-template-columns: 1.1fr 1.2fr; gap: 20px; }
        .od-props-grid-4 { display: grid; grid-template-columns: repeat(4, 1fr); gap: 16px; }
        .od-props-grid-3 { display: grid; grid-template-columns: repeat(3, 1fr); gap: 16px; }
        .od-unit-grid { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 16px; }
        .od-unit-card {
          position: relative;
          overflow: hidden;
          border: 1px solid var(--od-border);
          border-radius: 16px;
          background: var(--od-card);
          transition: transform 180ms ease, border-color 180ms ease, box-shadow 180ms ease;
        }
        .od-unit-card:hover {
          transform: translateY(-3px);
          border-color: rgba(234, 179, 8, 0.42);
          box-shadow: 0 16px 36px rgba(2, 6, 23, 0.22);
        }
        .od-unit-card-content {
          position: relative;
          z-index: 1;
          margin: -6px 12px 12px;
          border: 1px solid var(--od-kpi-glass-border);
          border-radius: 22px;
          background: linear-gradient(135deg, rgba(255,255,255,0.07), rgba(255,255,255,0.015)), var(--od-kpi-glass);
          backdrop-filter: blur(20px) saturate(145%);
          -webkit-backdrop-filter: blur(20px) saturate(145%);
          box-shadow: 0 16px 38px rgba(2,6,23,0.2), inset 0 1px rgba(255,255,255,0.24);
        }
        .od-unit-gallery {
          display: flex;
          height: 190px;
          overflow-x: auto;
          overflow-y: hidden;
          overscroll-behavior-x: contain;
          scroll-snap-type: x mandatory;
          scrollbar-color: rgba(234, 179, 8, 0.65) rgba(15, 23, 42, 0.35);
          scrollbar-width: thin;
          -webkit-overflow-scrolling: touch;
        }
        .od-unit-gallery-slide {
          position: relative;
          flex: 0 0 100%;
          height: 100%;
          overflow: hidden;
          padding: 0;
          border: 0;
          background: linear-gradient(135deg, #0f172a, #11192c);
          cursor: zoom-in;
          scroll-snap-align: start;
        }
        .od-unit-gallery-slide img { width: 100%; height: 100%; object-fit: cover; transition: transform 300ms ease; }
        .od-unit-gallery-slide:hover img { transform: scale(1.04); }
        .od-unit-gallery-placeholder {
          display: flex;
          flex: 0 0 100%;
          height: 100%;
          align-items: center;
          justify-content: center;
          flex-direction: column;
          gap: 8px;
          background: radial-gradient(circle at 50% 20%, rgba(234, 179, 8, 0.16), transparent 55%);
          color: var(--od-text-muted);
          font-size: 12px;
        }
        .od-unit-image-caption {
          position: absolute;
          inset: auto 0 0;
          padding: 30px 12px 12px;
          background: linear-gradient(transparent, rgba(2, 6, 23, 0.82));
          color: #fff;
          text-align: left;
          pointer-events: none;
        }
        .od-unit-price-grid { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 9px; }
        .od-hero { padding: 24px 32px 72px; isolation: isolate; }
        .od-hero::after {
          content: "";
          position: absolute;
          inset: auto 0 0;
          height: 112px;
          background: linear-gradient(180deg, transparent, var(--od-hero-fade));
          pointer-events: none;
          z-index: 0;
        }
        .od-hero > * { position: relative; z-index: 1; }
        .od-container {
          position: relative;
          z-index: 2;
          margin-top: -80px;
          padding: 24px 32px;
          display: flex;
          flex-direction: column;
          gap: 24px;
        }
        .od-modal-grid-2 { display: grid; grid-template-columns: 1fr 1fr; gap: 14px; }

        @media (max-width: 1100px) {
          .od-kpi-card { flex-basis: clamp(250px, 32vw, 300px); }
          .od-analytics-grid { grid-template-columns: 1fr; }
          .od-props-grid-4 { grid-template-columns: repeat(2, 1fr); }
          .od-props-grid-3 { grid-template-columns: repeat(2, 1fr); }
          .od-unit-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); }
        }

        @media (max-width: 768px) {
          .od-shell { flex-direction: column; padding-bottom: 78px; position: relative; }
          .od-sidebar {
            position: fixed;
            top: 0;
            left: 0;
            bottom: 0;
            z-index: 60;
            width: 270px;
            transform: translateX(-105%);
            box-shadow: 12px 0 35px rgba(0, 0, 0, 0.65);
          }
          .od-sidebar.open { transform: translateX(0); }
          .od-mobile-topbar {
            display: flex;
            align-items: center;
            justify-content: space-between;
            padding: 12px 16px;
            border-bottom: 1px solid var(--od-header-border);
            background: var(--od-header-glass);
            backdrop-filter: blur(16px) saturate(140%);
            -webkit-backdrop-filter: blur(16px) saturate(140%);
            box-shadow: var(--od-header-shadow);
            position: absolute;
            top: 0;
            left: 0;
            right: 0;
            z-index: 50;
          }
          .od-desktop-search { display: none; }
          .od-hero {
            min-height: 280px;
            padding: 104px 16px 48px;
            background-position: center 45% !important;
          }
          .od-hero h1 { font-size: 22px !important; }
          .od-container { margin-top: -70px; padding: 16px; gap: 18px; }
          .od-kpi-grid { gap: 12px; padding-inline: 4px; }
          .od-kpi-card { flex-basis: 84vw; min-height: 190px; padding: 22px; }
          .od-props-grid-4 { grid-template-columns: 1fr; }
          .od-props-grid-3 { grid-template-columns: 1fr; }
          .od-unit-grid { grid-template-columns: 1fr; }
          .od-modal-grid-2 { grid-template-columns: 1fr; }
          .od-mobile-bottom-nav {
            display: flex;
            align-items: center;
            justify-content: space-around;
            position: fixed;
            bottom: 0;
            left: 0;
            right: 0;
            height: 68px;
            z-index: 45;
            padding: 0 6px;
          }
        }

        @media (prefers-reduced-motion: reduce) {
          .od-kpi-grid { scroll-behavior: auto; }
        }
      </style>
      
    <!-- MOBILE DRAWER BACKDROP -->
      <%= if @mobile_menu_open do %>
        <div
          phx-click="toggle_mobile_menu"
          style="position: fixed; inset: 0; background: rgba(2,6,23,0.72); z-index: 55;"
        >
        </div>
      <% end %>
      
    <!-- MOBILE TOP HEADER BAR (Matches Mobile Mockup) -->
      <div class="od-mobile-topbar">
        <button
          phx-click="toggle_mobile_menu"
          aria-label="Open menu"
          style={"background: none; border: none; color: #{@header_text}; font-size: 22px; cursor: pointer; padding: 4px;"}
        >
          ☰
        </button>

        <div style="display: flex; align-items: center; gap: 8px;">
          <svg width="28" height="20" viewBox="0 0 42 30" fill="none">
            <path
              d="M4 17L21 4L38 17"
              stroke="#eab308"
              stroke-width="3.5"
              stroke-linecap="round"
              stroke-linejoin="round"
            />
            <path
              d="M11 16L21 8.5L31 16"
              stroke={@header_text}
              stroke-width="2.5"
              stroke-linecap="round"
              stroke-linejoin="round"
            />
          </svg>
          <div>
            <div style={"font-size: 15px; font-weight: 800; color: #{@header_text}; line-height: 1;"}>
              Home
            </div>
            <div style="font-size: 9px; color: #eab308; font-weight: 600;">Live Better</div>
          </div>
        </div>

        <div style="display: flex; align-items: center; gap: 8px;">
          <button
            phx-click="toggle_theme"
            class="btn-ghost rounded-full w-9 h-9 flex items-center justify-center shrink-0 cursor-pointer"
            style={"color: #{@header_text};"}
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
      </div>
      
    <!-- SIDEBAR (Desktop Fixed + Mobile Slide-Out Drawer) -->
      <aside
        class={"od-sidebar #{if @mobile_menu_open, do: "open", else: ""}"}
        style={"background: #{@bg_sidebar}; border-right: 1px solid #{@border_col};"}
      >
        <div>
          <!-- Brand Logo -->
          <div style="display: flex; flex-direction: column; align-items: center; margin-bottom: 28px; position: relative;">
            <div style="width: 46px; height: 34px; display: flex; align-items: center; justify-content: center;">
              <svg width="42" height="30" viewBox="0 0 42 30" fill="none">
                <path
                  d="M4 17L21 4L38 17"
                  stroke="#eab308"
                  stroke-width="3.2"
                  stroke-linecap="round"
                  stroke-linejoin="round"
                />
                <path
                  d="M11 16L21 8.5L31 16"
                  stroke={@text_primary}
                  stroke-width="2.5"
                  stroke-linecap="round"
                  stroke-linejoin="round"
                />
              </svg>
            </div>
            <div style={"font-size: 20px; font-weight: 800; letter-spacing: -0.02em; color: #{@text_primary};"}>
              Home
            </div>
            <div style="font-size: 11px; color: #eab308; font-weight: 500; margin-top: 2px;">
              Live Better
            </div>
          </div>
          
    <!-- Nav Items -->
          <nav style="display: flex; flex-direction: column; gap: 6px;">
            <button
              phx-click="switch_tab"
              phx-value-tab="overview"
              style={
                if @active_tab == "overview",
                  do: @sidebar_active_style,
                  else:
                    "display: flex; align-items: center; gap: 12px; padding: 12px 14px; border-radius: 12px; border: 1px solid transparent; background: transparent; color: #{@text_muted}; text-align: left; cursor: pointer;"
              }
            >
              <span style="font-size: 18px;">📊</span>
              <div>
                <div style="font-size: 13.5px; font-weight: 600;">Overview</div>
                <div style="font-size: 11px; opacity: 0.75;">Analytics and activity</div>
              </div>
            </button>

            <button
              phx-click="switch_tab"
              phx-value-tab="properties"
              style={
                if @active_tab == "properties",
                  do: @sidebar_active_style,
                  else:
                    "display: flex; align-items: center; gap: 12px; padding: 12px 14px; border-radius: 12px; border: 1px solid transparent; background: transparent; color: #{@text_muted}; text-align: left; cursor: pointer;"
              }
            >
              <span style="font-size: 18px;">🏢</span>
              <div>
                <div style="font-size: 13.5px; font-weight: 600;">My Properties</div>
                <div style="font-size: 11px; opacity: 0.75;">Properties and units</div>
              </div>
            </button>

            <button
              phx-click="switch_tab"
              phx-value-tab="inquiries"
              style={
                if @active_tab == "inquiries",
                  do: @sidebar_active_style,
                  else:
                    "display: flex; align-items: center; gap: 12px; padding: 12px 14px; border-radius: 12px; border: 1px solid transparent; background: transparent; color: #{@text_muted}; text-align: left; cursor: pointer;"
              }
            >
              <span style="font-size: 18px;">💬</span>
              <div>
                <div style="font-size: 13.5px; font-weight: 600;">Inquiries & Time</div>
                <div style="font-size: 11px; opacity: 0.75;">Prospective tenants</div>
              </div>
            </button>

            <button
              phx-click="switch_tab"
              phx-value-tab="profile"
              style={
                if @active_tab == "profile",
                  do: @sidebar_active_style,
                  else:
                    "display: flex; align-items: center; gap: 12px; padding: 12px 14px; border-radius: 12px; border: 1px solid transparent; background: transparent; color: #{@text_muted}; text-align: left; cursor: pointer;"
              }
            >
              <span style="font-size: 18px;">👤</span>
              <div>
                <div style="font-size: 13.5px; font-weight: 600;">Profile</div>
                <div style="font-size: 11px; opacity: 0.75;">Account details</div>
              </div>
            </button>
          </nav>
          
    <!-- PROMINENT ADD PROPERTY BUTTON -->
          <button
            phx-click="open_add_modal"
            style="width: 100%; margin-top: 24px; padding: 14px 16px; border-radius: 12px; border: none; background: linear-gradient(135deg, #eab308 0%, #ca8a04 100%); color: #090e1a; font-weight: 700; font-size: 14px; cursor: pointer; display: flex; align-items: center; justify-content: center; gap: 8px; box-shadow: 0 8px 20px rgba(234,179,8,0.28);"
          >
            <span style="font-size: 18px; font-weight: 800;">+</span> Add Property / Unit
          </button>
        </div>
        
    <!-- User Profile Footer -->
        <div style={"border-top: 1px solid #{@border_col}; padding-top: 16px; display: flex; align-items: center; gap: 12px;"}>
          <div style="width: 38px; height: 38px; border-radius: 50%; background: #1e3a8a; color: #93c5fd; font-weight: 700; font-size: 13px; display: flex; align-items: center; justify-content: center;">
            HM
          </div>
          <div>
            <div style="font-size: 13px; font-weight: 600;">Henry Masita</div>
            <div style={"font-size: 11px; color: #{@text_muted};"}>Landlord</div>
          </div>
        </div>
      </aside>
      
    <!-- MAIN CONTENT AREA -->
      <main style="flex: 1; display: flex; flex-direction: column; min-width: 0;">
        <!-- HERO BANNER HEADER -->
        <header
          class="od-hero"
          style={"--od-hero-fade: #{@hero_fade}; position: relative; background: #{@hero_overlay}, url('https://images.unsplash.com/photo-1600596542815-ffad4c1539a9?auto=format&fit=crop&w=1400&q=80') center/cover no-repeat;"}
        >
          <!-- Desktop Top Bar -->
          <div
            class="od-desktop-search"
            style="justify-content: space-between; align-items: center; gap: 16px; margin-bottom: 24px;"
          >
            <form phx-change="search" style="flex: 1; max-width: 380px;">
              <input
                type="text"
                name="q"
                value={@search_query}
                placeholder="🔍 Search properties, units, or viewers..."
                style={"width: 100%; padding: 10px 16px; border-radius: 999px; border: 1px solid #{@header_input_border}; background: #{@header_input_background}; color: #{@header_text}; font-size: 13px; outline: none;"}
              />
            </form>

            <div style="display: flex; align-items: center; gap: 12px;">
              <button
                phx-click="open_add_modal"
                style={"padding: 9px 16px; border-radius: 999px; border: 1px solid rgba(234,179,8,0.5); background: rgba(234,179,8,0.18); color: #{@header_action_text}; font-size: 12.5px; font-weight: 600; cursor: pointer;"}
              >
                + Quick Add
              </button>

              <button
                phx-click="toggle_theme"
                class="btn-ghost rounded-full w-9 h-9 flex items-center justify-center shrink-0 cursor-pointer"
                style={"color: #{@header_text};"}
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
          </div>

          <div class="od-hero-greeting">
            <h1 style={"margin: 0; font-size: 28px; font-weight: 800; color: #ffffff; letter-spacing: -0.02em; text-shadow: #{@header_title_shadow};"}>
              Welcome back, {current_user_first_name(@current_user)}👋
            </h1>
            <p style="margin: 6px 0 0 0; font-size: 13.5px; color: #e2e8f0; text-shadow: 0 1px 5px rgba(2,6,23,0.65);">
              Manage your properties with ease.
            </p>
          </div>
        </header>
        
    <!-- CORE CONTAINER -->
        <div class="od-container">
          <%!-- BALANCE CARDS (Scrollable Carousel) --%>
          <section
            id="owner-kpi-carousel"
            class="od-kpi-grid"
            phx-hook="OwnerKpiCarousel"
            data-interval="6500"
            role="region"
            aria-label="Owner balance cards"
            aria-roledescription="carousel"
            tabindex="0"
          >
            <!-- 1. Total Units -->
            <div class="od-kpi-card od-kpi-card-total" role="group" aria-roledescription="slide">
              <div class="od-kpi-card-heading">
                <span class="od-kpi-icon">
                  🏠
                </span>
                <span class="od-kpi-label">Total Units</span>
              </div>
              <div class="od-kpi-value">
                {@metrics.total}
              </div>
              <div class="od-kpi-caption">All properties</div>
            </div>
            
    <!-- 2. Occupied -->
            <div class="od-kpi-card od-kpi-card-occupied" role="group" aria-roledescription="slide">
              <div class="od-kpi-card-heading">
                <span class="od-kpi-icon">
                  ✓
                </span>
                <span class="od-kpi-label">Occupied</span>
              </div>
              <div class="od-kpi-value">
                {@metrics.occupied}
              </div>
              <div class="od-kpi-caption">{@metrics.occupancy_rate}% occupancy</div>
            </div>
            
    <!-- 3. Vacant / Available -->
            <div class="od-kpi-card od-kpi-card-vacant" role="group" aria-roledescription="slide">
              <div class="od-kpi-card-heading">
                <span class="od-kpi-icon">
                  🔑
                </span>
                <span class="od-kpi-label">Vacant</span>
              </div>
              <div class="od-kpi-value">
                {@metrics.vacant}
              </div>
              <div class="od-kpi-caption">Available units</div>
            </div>
            
    <!-- 4. Monthly Earnings -->
            <div class="od-kpi-card od-kpi-card-income" role="group" aria-roledescription="slide">
              <div class="od-kpi-card-heading">
                <span class="od-kpi-icon">
                  💰
                </span>
                <span class="od-kpi-label">Monthly Income</span>
              </div>
              <div class="od-kpi-value">
                {format_ksh(@metrics.earnings)}
              </div>
              <div class="od-kpi-caption">↑ +12%</div>
            </div>
          </section>
          
    <!-- TAB 1: OVERVIEW (Analytics, Time Spent & Who Viewed) -->
          <%= if @active_tab == "overview" do %>
            <!-- Properties Quick List (Matches Mobile Mockup Flow Immediately Below KPIs) -->
            <div style={"background: #{@bg_card}; border: 1px solid #{@border_col}; border-radius: 16px; padding: 18px;"}>
              <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 14px;">
                <h2 style="margin: 0; font-size: 16px; font-weight: 700;">🏢 Your Properties</h2>
                <button
                  phx-click="switch_tab"
                  phx-value-tab="properties"
                  style="background: none; border: none; color: #eab308; font-size: 12.5px; font-weight: 600; cursor: pointer;"
                >
                  View all →
                </button>
              </div>

              <div class="od-props-grid-4">
                <%= for prop <- @properties do %>
                  <% active_units = Enum.reject(prop.units, & &1.archived) %>
                  <% occ_count = Enum.count(active_units, &(&1.status == "occupied")) %>
                  <div
                    phx-click="select_property"
                    phx-value-id={prop.id}
                    style={"cursor: pointer; border-radius: 14px; overflow: hidden; border: 1px solid #{@border_col}; background: rgba(15,23,42,0.55); display: flex; flex-direction: column;"}
                  >
                    <div style={"position: relative; height: 105px; background: url('#{prop.cover_image_url || "/images/placeholder-property.jpg"}') center/cover;"}>
                      <span style="position: absolute; top: 8px; left: 8px; padding: 3px 8px; border-radius: 999px; font-size: 10px; font-weight: 700; background: rgba(15,23,42,0.85); color: #fde047;">
                        {prop.listing_status}
                      </span>
                      <span style="position: absolute; top: 8px; right: 8px; padding: 3px 8px; border-radius: 999px; font-size: 10px; font-weight: 700; background: rgba(16,185,129,0.92); color: #fff;">
                        {occ_count} / {length(active_units)} Occupied
                      </span>
                    </div>
                    <div style="padding: 12px; display: flex; justify-content: space-between; align-items: center;">
                      <div>
                        <div style="font-weight: 700; font-size: 14px; color: #f8fafc;">
                          {prop.title}
                        </div>
                        <div style="font-size: 11.5px; color: #94a3b8; margin-top: 2px;">
                          📍 {prop.location}
                        </div>
                      </div>
                      <span style="color: #94a3b8; font-size: 16px;">›</span>
                    </div>
                  </div>
                <% end %>
                
    <!-- Add New Property Card -->
                <div
                  phx-click="open_add_modal"
                  style="border-radius: 14px; border: 1.5px dashed rgba(234,179,8,0.55); background: rgba(234,179,8,0.06); display: flex; flex-direction: column; align-items: center; justify-content: center; padding: 18px; text-align: center; cursor: pointer;"
                >
                  <div style="font-size: 24px; margin-bottom: 6px;">🏡</div>
                  <div style="font-weight: 700; font-size: 13.5px; color: #fde047;">
                    + Add Property or Unit
                  </div>
                  <div style={"font-size: 11px; color: #{@text_muted}; margin-top: 3px;"}>
                    New listing or add unit
                  </div>
                </div>
              </div>
            </div>
            
    <!-- Engagement & Viewer Dwell Time Analytics -->
            <div class="od-analytics-grid">
              <!-- Property Engagement & Time Spent Analytics -->
              <div style={"background: #{@bg_card}; border: 1px solid #{@border_col}; border-radius: 16px; padding: 18px;"}>
                <div style="margin-bottom: 14px;">
                  <h2 style="margin: 0; font-size: 15.5px; font-weight: 700;">
                    📊 Property Engagement & Time Spent
                  </h2>
                  <p style={"margin: 4px 0 0 0; font-size: 12px; color: #{@text_muted};"}>
                    Total views and dwell performance per property
                  </p>
                </div>

                <div style="display: flex; flex-direction: column; gap: 12px;">
                  <%= for prop <- @properties do %>
                    <% active_units = Enum.reject(prop.units, & &1.archived) %>
                    <% total_views = active_units |> Enum.map(& &1.views) |> Enum.sum() %>
                    <% bar_pct = min(100, div(total_views, 10)) %>
                    <div style={"padding: 12px; border-radius: 12px; background: rgba(255,255,255,0.03); border: 1px solid #{@border_col};"}>
                      <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 6px; gap: 8px;">
                        <span style="font-weight: 700; font-size: 13.5px;">{prop.title}</span>
                        <span style="font-size: 12px; font-weight: 700; color: #60a5fa; white-space: nowrap;">
                          {total_views} views
                        </span>
                      </div>
                      <div style="width: 100%; height: 7px; background: rgba(255,255,255,0.08); border-radius: 999px; overflow: hidden;">
                        <div style={"width: #{bar_pct}%; height: 100%; background: linear-gradient(90deg, #3b82f6, #eab308); border-radius: 999px;"}>
                        </div>
                      </div>
                      <div style={"display: flex; justify-content: space-between; margin-top: 6px; font-size: 11px; color: #{@text_muted};"}>
                        <span>Units: {length(active_units)}</span>
                        <span>
                          Status: <strong style="color: #eab308;">{prop.listing_status}</strong>
                        </span>
                      </div>
                    </div>
                  <% end %>
                </div>
              </div>
              
    <!-- Who Viewed & Time Spent (Actionable Recommendations) -->
              <div style={"background: #{@bg_card}; border: 1px solid #{@border_col}; border-radius: 16px; padding: 18px;"}>
                <div style="margin-bottom: 14px;">
                  <h2 style="margin: 0; font-size: 15.5px; font-weight: 700;">
                    ⏱️ Who Viewed & Dwell Time
                  </h2>
                  <p style={"margin: 4px 0 0 0; font-size: 12px; color: #{@text_muted};"}>
                    Send detailed recommendations to engaged visitors
                  </p>
                </div>

                <div style="display: flex; flex-direction: column; gap: 10px;">
                  <%= for item <- @viewer_analytics do %>
                    <div style={"display: flex; justify-content: space-between; align-items: center; gap: 10px; padding: 12px; border-radius: 12px; background: rgba(255,255,255,0.025); border: 1px solid #{@border_col}; flex-wrap: wrap;"}>
                      <div style="min-width: 0; flex: 1;">
                        <div style="display: flex; align-items: center; gap: 6px; flex-wrap: wrap;">
                          <span style="font-weight: 700; font-size: 13.5px;">{item.visitor}</span>
                          <span style="font-size: 10.5px; padding: 2px 7px; border-radius: 999px; background: rgba(234,179,8,0.16); color: #fde047;">
                            {item.status}
                          </span>
                        </div>
                        <div style={"font-size: 12px; color: #{@text_muted}; margin-top: 4px;"}>
                          <strong style={"color: #{@text_primary};"}>{item.unit}</strong>
                          ({item.property}) •
                          <span style="color: #34d399; font-weight: 600;">{item.time_spent}</span>
                        </div>
                      </div>

                      <button
                        phx-click="open_recommend_modal"
                        phx-value-visitor={item.visitor}
                        phx-value-unit={item.unit}
                        phx-value-property={item.property}
                        style="padding: 8px 12px; border-radius: 10px; border: 1px solid rgba(96,165,250,0.4); background: rgba(59,130,246,0.15); color: #93c5fd; font-size: 12px; font-weight: 600; cursor: pointer; white-space: nowrap;"
                      >
                        ✉️ Recommend
                      </button>
                    </div>
                  <% end %>
                </div>
              </div>
            </div>
          <% end %>
          
    <!-- TAB 2: PROPERTY MANAGEMENT WORKSPACE -->
          <%= if @active_tab == "properties" do %>
            <section style="display: flex; flex-direction: column; gap: 18px;">
              <!-- Property Selector Cards -->
              <div class="od-props-grid-3">
                <%= for prop <- @properties do %>
                  <% is_selected = @selected_prop && @selected_prop.id == prop.id %>
                  <div
                    phx-click="select_property"
                    phx-value-id={prop.id}
                    style={"cursor: pointer; padding: 15px; border-radius: 14px; background: #{@bg_card}; border: #{if is_selected, do: "2px solid #eab308", else: "1px solid #{@border_col}"};"}
                  >
                    <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 8px;">
                      <div>
                        <div style="font-weight: 800; font-size: 15px;">{prop.title}</div>
                        <div style={"font-size: 12px; color: #{@text_muted}; margin-top: 3px;"}>
                          📍 {prop.location}
                        </div>
                      </div>
                      <span style={
                        if prop.listing_status == "Available" or prop.status == "Published",
                          do:
                            "padding: 3px 8px; border-radius: 999px; font-size: 10.5px; font-weight: 700; background: rgba(16,185,129,0.18); color: #34d399; white-space: nowrap;",
                          else:
                            "padding: 3px 8px; border-radius: 999px; font-size: 10.5px; font-weight: 700; background: rgba(59,130,246,0.18); color: #60a5fa; white-space: nowrap;"
                      }>
                        {prop.listing_status || prop.status}
                      </span>
                    </div>

                    <div style="display: flex; flex-wrap: wrap; gap: 6px; margin-top: 12px; padding-top: 10px; border-top: 1px solid rgba(255,255,255,0.07); font-size: 11px;">
                      <span style={
                        if prop.listing_status == "Draft",
                          do:
                            "padding: 3px 8px; border-radius: 6px; background: rgba(245,158,11,0.2); color: #fbbf24; font-weight: 600;",
                          else:
                            "padding: 3px 8px; border-radius: 6px; background: rgba(16,185,129,0.15); color: #6ee7b7; font-weight: 600;"
                      }>
                        Listing: {prop.listing_status}
                      </span>

                      <span style={"padding: 3px 8px; border-radius: 6px; background: rgba(148,163,184,0.15); color: #{@text_muted}; font-weight: 600;"}>
                        Mgmt: {prop.management_status}
                      </span>

                      <%= if prop.listing_status == "Draft" do %>
                        <button
                          phx-click="resume_or_publish_draft"
                          phx-value-id={prop.id}
                          style="margin-left: auto; padding: 3px 9px; border-radius: 6px; border: none; background: #eab308; color: #090e1a; font-weight: 700; font-size: 11px; cursor: pointer;"
                        >
                          Publish Draft
                        </button>
                      <% end %>
                    </div>
                  </div>
                <% end %>
              </div>
              
    <!-- Selected Property Units Control Panel -->
              <%= if @selected_prop do %>
                <div style={"background: #{@bg_card}; border: 1px solid #{@border_col}; border-radius: 16px; padding: 18px;"}>
                  <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 16px; flex-wrap: wrap; gap: 10px;">
                    <div>
                      <div style="display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
                        <h2 style="margin: 0; font-size: 17px; font-weight: 800;">
                          {@selected_prop.title} — Units
                        </h2>
                        <span style="padding: 2px 8px; border-radius: 999px; font-size: 11px; font-weight: 700; background: rgba(234,179,8,0.18); color: #fde047;">
                          {@selected_prop.listing_status}
                        </span>
                      </div>
                      <p style={"margin: 4px 0 0 0; font-size: 12px; color: #{@text_muted};"}>
                        📍 {@selected_prop.location} • Mgmt:
                        <strong>{@selected_prop.management_status}</strong>
                      </p>
                    </div>

                    <button
                      phx-click="open_add_modal"
                      style="padding: 9px 14px; border-radius: 10px; border: none; background: #eab308; color: #090e1a; font-weight: 700; font-size: 12.5px; cursor: pointer;"
                    >
                      + Add Unit
                    </button>
                  </div>

                  <% visible_units = Enum.reject(@selected_prop.units, & &1.archived) %>
                  <%= if visible_units == [] do %>
                    <div style={"padding: 28px; text-align: center; border: 1px dashed #{@border_col}; border-radius: 12px; color: #{@text_muted}; font-size: 13px;"}>
                      No active units yet. Tap <strong>+ Add Unit</strong> to add a unit.
                    </div>
                  <% else %>
                    <div class="od-unit-grid">
                      <%= for unit <- visible_units do %>
                        <article class="od-unit-card">
                          <div class="od-unit-media" style="position: relative; background: #0f172a;">
                            <div class="od-unit-gallery" aria-label={"Photos for #{unit.name}"}>
                              <%= if unit.images != [] do %>
                                <%= for {image, index} <- Enum.with_index(unit.images) do %>
                                  <button
                                    type="button"
                                    class="od-unit-gallery-slide"
                                    phx-click="open_unit_image"
                                    phx-value-prop_id={@selected_prop.id}
                                    phx-value-unit_id={unit.id}
                                    phx-value-image_index={index}
                                    aria-label={"Expand photo #{index + 1} of #{unit.name}"}
                                  >
                                    <img
                                      src={image.url}
                                      alt={image.label || "Photo of #{unit.name}"}
                                      loading="lazy"
                                    />
                                    <%= if (image.label && image.label != "") ||
                                      (image.note && image.note != "") do %>
                                      <div class="od-unit-image-caption">
                                        <%= if image.label && image.label != "" do %>
                                          <div style="font-size: 12px; font-weight: 800;">
                                            {image.label}
                                          </div>
                                        <% end %>
                                        <%= if image.note && image.note != "" do %>
                                          <div style="margin-top: 3px; font-size: 11px; opacity: 0.9;">
                                            {image.note}
                                          </div>
                                        <% end %>
                                      </div>
                                    <% end %>
                                  </button>
                                <% end %>
                              <% else %>
                                <div class="od-unit-gallery-placeholder">
                                  <span style="font-size: 38px;">🏠</span>
                                  <span>No unit photos yet</span>
                                </div>
                              <% end %>
                            </div>

                            <%= if unit.image_count > 1 do %>
                              <span style="position: absolute; bottom: 12px; right: 12px; padding: 5px 9px; border-radius: 999px; background: rgba(2,6,23,0.78); color: #fff; font-size: 10px; font-weight: 700; pointer-events: none;">
                                Scroll • {unit.image_count} photos
                              </span>
                            <% end %>

                            <span style="position: absolute; top: 12px; left: 12px; padding: 5px 9px; border: 1px solid rgba(255,255,255,0.18); border-radius: 999px; background: rgba(15,23,42,0.72); color: #f8fafc; font-size: 10px; font-weight: 700; text-transform: uppercase; letter-spacing: 0.06em; backdrop-filter: blur(8px);">
                              {unit_type_label(unit.type)}
                            </span>

                            <span style={"position: absolute; top: 12px; right: 12px; padding: 5px 9px; border-radius: 999px; font-size: 10px; font-weight: 700; text-transform: capitalize; #{status_badge_style(unit.status)}"}>
                              {unit.status}
                            </span>
                          </div>

                          <div
                            class="od-unit-card-content"
                            style="display: flex; flex-direction: column; gap: 14px; padding: 20px;"
                          >
                            <div>
                              <h3 style="margin: 0; font-size: 17px; font-weight: 800; letter-spacing: -0.02em;">
                                {unit.name}
                              </h3>
                              <div style={"margin-top: 4px; color: #{@text_muted}; font-size: 12px;"}>
                                {unit_type_label(unit.type)} unit
                              </div>
                            </div>

                            <%= case unit.type do %>
                              <% "airbnb" -> %>
                                <div class="od-unit-price-grid">
                                  <div style="padding: 11px; border: 1px solid rgba(234,179,8,0.18); border-radius: 11px; background: rgba(234,179,8,0.07);">
                                    <div style={"color: #{@text_muted}; font-size: 10px; font-weight: 700; text-transform: uppercase; letter-spacing: 0.06em;"}>
                                      Per night
                                    </div>
                                    <div style={"margin-top: 4px; color: #{if(@theme == "dark", do: "#fde047", else: "#854d0e")}; font-size: 15px; font-weight: 800;"}>
                                      {format_unit_price(unit.night_price)}
                                    </div>
                                  </div>
                                  <div style="padding: 11px; border: 1px solid rgba(59,130,246,0.2); border-radius: 11px; background: rgba(59,130,246,0.07);">
                                    <div style={"color: #{@text_muted}; font-size: 10px; font-weight: 700; text-transform: uppercase; letter-spacing: 0.06em;"}>
                                      Per day
                                    </div>
                                    <div style={"margin-top: 4px; color: #{if(@theme == "dark", do: "#93c5fd", else: "#1d4ed8")}; font-size: 15px; font-weight: 800;"}>
                                      {format_unit_price(unit.day_price)}
                                    </div>
                                  </div>
                                </div>
                              <% "buy" -> %>
                                <div style="padding: 11px; border: 1px solid rgba(234,179,8,0.18); border-radius: 11px; background: rgba(234,179,8,0.07);">
                                  <div style={"color: #{@text_muted}; font-size: 10px; font-weight: 700; text-transform: uppercase; letter-spacing: 0.06em;"}>
                                    Sale price
                                  </div>
                                  <div style={"margin-top: 4px; color: #{if(@theme == "dark", do: "#fde047", else: "#854d0e")}; font-size: 17px; font-weight: 800;"}>
                                    {format_unit_price(unit.sale_price)}
                                  </div>
                                </div>
                              <% _ -> %>
                                <div style="padding: 11px; border: 1px solid rgba(234,179,8,0.18); border-radius: 11px; background: rgba(234,179,8,0.07);">
                                  <div style={"color: #{@text_muted}; font-size: 10px; font-weight: 700; text-transform: uppercase; letter-spacing: 0.06em;"}>
                                    Monthly rent
                                  </div>
                                  <div style={"margin-top: 4px; color: #{if(@theme == "dark", do: "#fde047", else: "#854d0e")}; font-size: 17px; font-weight: 800;"}>
                                    {format_unit_price(unit.monthly_price)}
                                  </div>
                                </div>
                            <% end %>

                            <div style={"padding: 11px; border: 1px solid #{@border_col}; border-radius: 11px; background: rgba(148,163,184,0.04);"}>
                              <div style={"color: #{@text_muted}; font-size: 10px; font-weight: 700; text-transform: uppercase; letter-spacing: 0.06em;"}>
                                Unit notes
                              </div>
                              <p style={"margin: 5px 0 0; color: #{@text_primary}; font-size: 12px; line-height: 1.55; overflow-wrap: anywhere;"}>
                                <%= if unit.notes && String.trim(unit.notes) != "" do %>
                                  {unit.notes}
                                <% else %>
                                  No notes added yet.
                                <% end %>
                              </p>
                            </div>

                            <div style={"display: flex; justify-content: space-between; gap: 10px; padding: 10px 11px; border: 1px solid #{@border_col}; border-radius: 11px; color: #{@text_muted}; font-size: 11px;"}>
                              <span>
                                👁️
                                <strong style={"color: #{if(@theme == "dark", do: "#60a5fa", else: "#1d4ed8")};"}>
                                  {unit.views}
                                </strong>
                                views
                              </span>
                              <span>
                                ⏱ Avg dwell:
                                <strong style={"color: #{if(@theme == "dark", do: "#34d399", else: "#047857")};"}>
                                  {unit.avg_time}
                                </strong>
                              </span>
                            </div>

                            <div style="display: flex; flex-wrap: wrap; gap: 6px;">
                              <%= for {label, status} <- [
                                {"Occupied", "occupied"},
                                {"Available", "available"},
                                {"Vacant", "vacant"},
                                {"Unavailable", "unavailable"}
                              ] do %>
                                <button
                                  phx-click="set_unit_status"
                                  phx-value-prop_id={@selected_prop.id}
                                  phx-value-unit_id={unit.id}
                                  phx-value-status={status}
                                  style={"padding: 6px 8px; border: 1px solid rgba(148,163,184,0.2); border-radius: 8px; background: rgba(148,163,184,0.08); color: #{@text_primary}; font-size: 10px; font-weight: 700; cursor: pointer; transition: background 150ms ease;"}
                                >
                                  {label}
                                </button>
                              <% end %>
                            </div>

                            <%= if unit.status == "unavailable" && unit.unavailable_until do %>
                              <div style={"color: #{@text_muted}; font-size: 11px;"}>
                                Unavailable until {Date.to_iso8601(unit.unavailable_until)}
                              </div>
                            <% end %>

                            <div style="display: grid; grid-template-columns: 1.2fr 1fr 1fr; gap: 7px;">
                              <button
                                phx-click="open_unit_inquiries"
                                phx-value-prop_id={@selected_prop.id}
                                phx-value-unit_id={unit.id}
                                style="padding: 8px 6px; border: 1px solid rgba(234,179,8,0.32); border-radius: 9px; background: rgba(234,179,8,0.1); color: #fde047; font-size: 10.5px; font-weight: 700; cursor: pointer;"
                              >
                                💬 {unit.inquiries}
                              </button>
                              <button
                                phx-click="open_edit_unit"
                                phx-value-prop_id={@selected_prop.id}
                                phx-value-unit_id={unit.id}
                                style={"padding: 8px 6px; border: 1px solid rgba(148,163,184,0.2); border-radius: 9px; background: rgba(148,163,184,0.08); color: #{@text_primary}; font-size: 10.5px; cursor: pointer;"}
                              >
                                ✏️ Edit
                              </button>
                              <button
                                phx-click="archive_unit"
                                phx-value-prop_id={@selected_prop.id}
                                phx-value-unit_id={unit.id}
                                style="padding: 8px 6px; border: 1px solid rgba(239,68,68,0.28); border-radius: 9px; background: rgba(239,68,68,0.08); color: #fca5a5; font-size: 10.5px; cursor: pointer;"
                              >
                                Archive
                              </button>
                            </div>
                          </div>
                        </article>
                      <% end %>
                    </div>
                  <% end %>
                </div>
              <% end %>
            </section>
          <% end %>
          
    <!-- TAB 3: INQUIRIES -->
          <%= if @active_tab == "inquiries" do %>
            <div style={"background: #{@bg_card}; border: 1px solid #{@border_col}; border-radius: 16px; padding: 18px;"}>
              <h2 style="margin: 0 0 14px 0; font-size: 17px; font-weight: 800;">
                💬 Prospective Tenant Inquiries & Dwell Time
              </h2>
              <div style="display: flex; flex-direction: column; gap: 12px;">
                <%= for item <- @viewer_analytics do %>
                  <div style={"display: flex; justify-content: space-between; align-items: center; gap: 10px; padding: 14px; border-radius: 12px; border: 1px solid #{@border_col}; background: rgba(255,255,255,0.02); flex-wrap: wrap;"}>
                    <div>
                      <div style="font-weight: 700; font-size: 14px;">
                        {item.visitor} — <span style="color: #eab308;">{item.unit}</span>
                        ({item.property})
                      </div>
                      <div style={"font-size: 12px; color: #{@text_muted}; margin-top: 4px;"}>
                        Dwell Time: <strong style="color: #34d399;">{item.time_spent}</strong>
                        • Visits: {item.visits} • {item.last_seen}
                      </div>
                    </div>
                    <button
                      phx-click="open_recommend_modal"
                      phx-value-visitor={item.visitor}
                      phx-value-unit={item.unit}
                      phx-value-property={item.property}
                      style="padding: 8px 14px; border-radius: 10px; border: none; background: #eab308; color: #090e1a; font-weight: 700; font-size: 12px; cursor: pointer;"
                    >
                      Send Recommendation
                    </button>
                  </div>
                <% end %>
              </div>
            </div>
          <% end %>

          <%= if @active_tab == "profile" do %>
            <section
              id="owner-profile-panel"
              style={"background: #{@bg_card}; border: 1px solid #{@border_col}; border-radius: 18px; padding: 22px;"}
            >
              <h2 style="margin: 0 0 18px; font-size: 18px; font-weight: 800;">Profile</h2>
              <div style="display: flex; align-items: center; gap: 14px; margin-bottom: 20px;">
                <div style="width: 58px; height: 58px; border-radius: 50%; background: #1e3a8a; color: #bfdbfe; display: flex; align-items: center; justify-content: center; font-size: 18px; font-weight: 800;">
                  HM
                </div>
                <div>
                  <div style="font-size: 17px; font-weight: 700;">Henry Masita</div>
                  <div style={"margin-top: 3px; color: #{@text_muted}; font-size: 13px;"}>
                    Landlord
                  </div>
                </div>
              </div>
              <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(180px, 1fr)); gap: 12px;">
                <div style={"padding: 14px; border: 1px solid #{@border_col}; border-radius: 12px;"}>
                  <div style={"color: #{@text_muted}; font-size: 12px;"}>Full name</div>
                  <div style="margin-top: 5px; font-size: 14px; font-weight: 600;">Henry Masita</div>
                </div>
                <div style={"padding: 14px; border: 1px solid #{@border_col}; border-radius: 12px;"}>
                  <div style={"color: #{@text_muted}; font-size: 12px;"}>Account role</div>
                  <div style="margin-top: 5px; font-size: 14px; font-weight: 600;">Landlord</div>
                </div>
              </div>
            </section>
          <% end %>
        </div>
      </main>
      
    <!-- MOBILE FIXED BOTTOM NAVIGATION BAR (Matches Mobile Mockup) -->
      <nav
        class="od-mobile-bottom-nav"
        style={"background: #{@bg_sidebar}; border-top: 1px solid #{@border_col};"}
      >
        <button
          phx-click="switch_tab"
          phx-value-tab="overview"
          style={"background: none; border: none; display: flex; flex-direction: column; align-items: center; gap: 3px; color: #{if @active_tab == "overview", do: "#eab308", else: @text_muted}; font-size: 10.5px; font-weight: 600; cursor: pointer;"}
        >
          <span style="font-size: 18px;">🏠</span>
          <span>Home</span>
        </button>

        <button
          phx-click="switch_tab"
          phx-value-tab="properties"
          style={"background: none; border: none; display: flex; flex-direction: column; align-items: center; gap: 3px; color: #{if @active_tab == "properties", do: "#eab308", else: @text_muted}; font-size: 10.5px; font-weight: 600; cursor: pointer;"}
        >
          <span style="font-size: 18px;">🏢</span>
          <span>Properties</span>
        </button>
        
    <!-- Center Prominent + Action Button -->
        <button
          phx-click="open_add_modal"
          aria-label="Add Property or Unit"
          style="width: 48px; height: 48px; border-radius: 50%; border: none; background: linear-gradient(135deg, #eab308 0%, #ca8a04 100%); color: #090e1a; font-size: 24px; font-weight: 800; display: flex; align-items: center; justify-content: center; margin-top: -18px; box-shadow: 0 6px 18px rgba(234,179,8,0.45); cursor: pointer;"
        >
          +
        </button>

        <button
          phx-click="switch_tab"
          phx-value-tab="inquiries"
          style={"background: none; border: none; display: flex; flex-direction: column; align-items: center; gap: 3px; color: #{if @active_tab == "inquiries", do: "#eab308", else: @text_muted}; font-size: 10.5px; font-weight: 600; cursor: pointer;"}
        >
          <span style="font-size: 18px;">💬</span>
          <span>Inquiries</span>
        </button>

        <button
          phx-click="switch_tab"
          phx-value-tab="profile"
          style={"background: none; border: none; display: flex; flex-direction: column; align-items: center; gap: 3px; color: #{if @active_tab == "profile", do: "#eab308", else: @text_muted}; font-size: 10.5px; font-weight: 600; cursor: pointer;"}
        >
          <span style="font-size: 18px;">👤</span>
          <span>Profile</span>
        </button>
      </nav>
      
    <!-- MODAL 1: PROMINENT ADD PROPERTY / UNIT CONFIRMATION MODAL -->
      <%= if @show_add_choice_modal do %>
        <div style="position: fixed; inset: 0; background: rgba(2,6,23,0.82); backdrop-filter: blur(6px); display: flex; align-items: center; justify-content: center; z-index: 70; padding: 16px;">
          <div style={"width: 100%; max-width: 500px; max-height: 90vh; overflow-y: auto; background: #{@bg_card}; border: 1px solid #{@border_col}; border-radius: 18px; padding: 22px; color: #{@text_primary}; box-shadow: 0 25px 50px rgba(0,0,0,0.32);"}>
            <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 14px;">
              <h3 style="margin: 0; font-size: 17px; font-weight: 800;">
                {case @add_mode do
                  nil -> "What would you like to add?"
                  "property" -> "Add New Property"
                  "unit" -> "Add Unit to Existing Property"
                end}
              </h3>
              <button
                phx-click="close_modals"
                style={"background: none; border: none; color: #{@text_muted}; font-size: 20px; cursor: pointer;"}
              >
                ✕
              </button>
            </div>

            <%= if is_nil(@add_mode) do %>
              <p style={"font-size: 13px; color: #{@text_muted}; margin: 0 0 16px 0;"}>
                Confirm whether you are registering a brand-new property or adding a unit under an existing property.
              </p>

              <div class="od-modal-grid-2">
                <button
                  phx-click="choose_add_mode"
                  phx-value-mode="property"
                  style={"padding: 18px 14px; border-radius: 14px; border: 1px solid rgba(234,179,8,0.45); background: rgba(234,179,8,0.1); color: #{@text_primary}; text-align: center; cursor: pointer;"}
                >
                  <div style="font-size: 26px; margin-bottom: 6px;">🏢</div>
                  <div style={"font-weight: 700; font-size: 14px; color: #{if @theme == "dark", do: "#fde047", else: "#854d0e"};"}>
                    New Property
                  </div>
                  <div style={"font-size: 11.5px; color: #{@text_muted}; margin-top: 4px;"}>
                    Create a new building or estate (supports Drafts)
                  </div>
                </button>

                <button
                  phx-click="choose_add_mode"
                  phx-value-mode="unit"
                  style={"padding: 18px 14px; border-radius: 14px; border: 1px solid rgba(59,130,246,0.45); background: rgba(59,130,246,0.1); color: #{@text_primary}; text-align: center; cursor: pointer;"}
                >
                  <div style="font-size: 26px; margin-bottom: 6px;">🔑</div>
                  <div style={"font-weight: 700; font-size: 14px; color: #{if @theme == "dark", do: "#93c5fd", else: "#1d4ed8"};"}>
                    New Unit
                  </div>
                  <div style={"font-size: 11.5px; color: #{@text_muted}; margin-top: 4px;"}>
                    Add an apartment or suite under an existing property
                  </div>
                </button>
              </div>
            <% end %>

            <%= if @add_mode == "property" do %>
              <form
                phx-submit="save_property"
                phx-change="validate_property"
                style="display: flex; flex-direction: column; gap: 14px;"
              >
                <%!-- Property Name --%>
                <div>
                  <label style={@modal_label_style}>
                    Property Name
                  </label>
                  <input
                    type="text"
                    name="property[name]"
                    value={@property_form["name"] || ""}
                    placeholder="e.g. Kilimani Heights or The Glass Pavilion"
                    required
                    style={@modal_input_style}
                  />
                </div>

                <%!-- Location --%>
                <div>
                  <label style={@modal_label_style}>
                    Location
                  </label>
                  <input
                    type="text"
                    name="property[location]"
                    value={@property_form["location"] || ""}
                    placeholder="e.g. Kilimani, Nairobi"
                    required
                    style={@modal_input_style}
                  />
                </div>

                <%!-- Purpose / Top Tabs (Airbnb | Rent | Buy) --%>
                <div>
                  <label style={@modal_label_style}>
                    Listing Purpose (Select one or more tabs)
                  </label>
                  <p style={"margin: 2px 0 8px; font-size: 12px; color: #{@text_muted};"}>
                    Choose where this property container appears on Home. Exact pricing &amp; mode are fine-tuned per unit next.
                  </p>
                  <div style="display: grid; grid-template-columns: repeat(3, 1fr); gap: 8px;">
                    <%= for {key, label} <- [{"airbnb", "Airbnb"}, {"rent", "Rent"}, {"buy", "Buy"}] do %>
                      <% checked? = key in (@property_form["purposes"] || []) %>
                      <label style={"display: flex; align-items: center; gap: 8px; padding: 9px 10px; border-radius: 10px; cursor: pointer; font-size: 13px; font-weight: 600; border: 1px solid #{if checked?, do: "#eab308", else: if(@theme == "dark", do: "rgba(148,163,184,0.25)", else: "rgba(15,23,42,0.14)")}; background: #{if checked?, do: "rgba(234,179,8,0.14)", else: "transparent"};"}>
                        <input
                          type="checkbox"
                          name="property[purposes][]"
                          value={key}
                          checked={checked?}
                          style="accent-color: #eab308; width: 15px; height: 15px;"
                        />
                        <span>{label}</span>
                      </label>
                    <% end %>
                  </div>
                </div>

                <%!-- Management Status + Auto-availability Note --%>
                <div>
                  <label style={@modal_label_style}>
                    Management Status
                  </label>
                  <select
                    name="property[management_status]"
                    style={@modal_input_style}
                  >
                    <option
                      value="Active"
                      selected={(@property_form["management_status"] || "Active") == "Active"}
                    >
                      Active
                    </option>
                    <option
                      value="Under Renovation"
                      selected={@property_form["management_status"] == "Under Renovation"}
                    >
                      Under Renovation
                    </option>
                    <option
                      value="Onboarding"
                      selected={@property_form["management_status"] == "Onboarding"}
                    >
                      Onboarding
                    </option>
                  </select>
                  <div style={"margin-top: 8px; padding: 9px 11px; border-radius: 9px; font-size: 12px; line-height: 1.4; background: #{if @theme == "dark", do: "rgba(59,130,246,0.12)", else: "rgba(59,130,246,0.08)"}; border: 1px solid rgba(59,130,246,0.3); color: #{if @theme == "dark", do: "#93c5fd", else: "#1d4ed8"};"}>
                    ℹ️ <strong>Auto-Availability:</strong>
                    Newly created properties start with <em>pending status</em>
                    and automatically go live once you add at least one unit inside.
                  </div>
                </div>

                <%!-- 1. Background / Cover Image (Primary Card Image) --%>
                <div>
                  <div style="display: flex; justify-content: space-between; align-items: baseline; gap: 8px;">
                    <label style={@modal_label_style}>
                      Background / Cover Image
                    </label>
                    <span style={"font-size: 11px; color: #{if @theme == "dark", do: "#fde047", else: "#854d0e"};"}>
                      Used as main card background
                    </span>
                  </div>

                  <div style={"margin-top: 6px; padding: 12px; border-radius: 12px; border: 1px solid rgba(234,179,8,0.4); background: #{if @theme == "dark", do: "rgba(234,179,8,0.06)", else: "rgba(234,179,8,0.05)"};"}>
                    <.live_file_input
                      upload={@uploads.cover_image}
                      style="width: 100%; font-size: 12px;"
                    />

                    <%= for err <- upload_errors(@uploads.cover_image) do %>
                      <p style="margin: 6px 0 0; font-size: 12px; color: #ef4444;">
                        {Phoenix.Naming.humanize(err)}
                      </p>
                    <% end %>

                    <%= for entry <- @uploads.cover_image.entries do %>
                      <div style={"margin-top: 10px; padding: 10px; border-radius: 10px; border: 1px solid #{if @theme == "dark", do: "rgba(148,163,184,0.2)", else: "rgba(15,23,42,0.12)"}; background: #{if @theme == "dark", do: "rgba(30,41,59,0.65)", else: "#ffffff"}; display: flex; flex-direction: column; gap: 8px;"}>
                        <div style="display: flex; align-items: center; justify-content: space-between; gap: 10px;">
                          <div style="display: flex; align-items: center; gap: 10px; min-width: 0;">
                            <.live_img_preview
                              entry={entry}
                              style="width: 58px; height: 58px; object-fit: cover; border-radius: 8px; flex-shrink: 0;"
                            />
                            <div style="min-width: 0;">
                              <div style="font-size: 12px; font-weight: 700; white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">
                                {entry.client_name}
                              </div>
                              <div style={"font-size: 11px; color: #{@text_muted};"}>
                                Background image • {entry.progress}% uploaded
                              </div>
                            </div>
                          </div>

                          <button
                            type="button"
                            phx-click="cancel_cover_upload"
                            phx-value-ref={entry.ref}
                            style="background: transparent; border: none; color: #ef4444; font-size: 12px; font-weight: 700; cursor: pointer; padding: 4px 6px;"
                          >
                            Remove
                          </button>
                        </div>

                        <input
                          type="text"
                          name="cover_meta[label]"
                          value={(@cover_meta || %{})["label"] || ""}
                          placeholder="Optional space tag (e.g. EXTERIOR, LIVING ROOM)"
                          style={@modal_input_style}
                        />

                        <textarea
                          name="cover_meta[note]"
                          rows="2"
                          placeholder="Optional note — e.g. Floor-to-ceiling glass walls. Morning light floods the space at 7 AM."
                          style={@modal_input_style}
                        ><%= (@cover_meta || %{})["note"] || "" %></textarea>
                      </div>
                    <% end %>
                  </div>
                </div>

                <%!-- 2. Additional Property Images (Up to 4 via "+ Add Photo") + Optional Label & Note --%>
                <% staged_photos = @staged_property_images || [] %>
                <div>
                  <div style="display: flex; justify-content: space-between; align-items: center; gap: 8px;">
                    <div>
                      <label style={@modal_label_style}>
                        Additional Property Photos ({length(staged_photos)}/4)
                      </label>
                      <span style={"display: block; font-size: 11px; color: #{@text_muted};"}>
                        Add up to 4 extra photos one by one with optional tags &amp; notes
                      </span>
                    </div>

                    <%= if length(staged_photos) < 4 do %>
                      <label
                        for={@uploads.property_images.ref}
                        style="padding: 6px 12px; border-radius: 8px; border: 1px solid rgba(234,179,8,0.55); background: rgba(234,179,8,0.14); color: #eab308; font-size: 12px; font-weight: 700; cursor: pointer; display: inline-flex; align-items: center; gap: 4px; white-space: nowrap;"
                      >
                        + Add Photo
                      </label>
                    <% end %>
                  </div>

                  <.live_file_input upload={@uploads.property_images} style="display: none;" />

                  <div style={"margin-top: 8px; padding: 12px; border-radius: 12px; border: 1px dashed #{if @theme == "dark", do: "rgba(148,163,184,0.35)", else: "rgba(15,23,42,0.22)"}; background: #{if @theme == "dark", do: "rgba(15,23,42,0.35)", else: "rgba(248,250,252,0.8)"};"}>
                    <%= for err <- upload_errors(@uploads.property_images) do %>
                      <p style="margin: 0 0 8px; font-size: 12px; color: #ef4444;">
                        {Phoenix.Naming.humanize(err)}
                      </p>
                    <% end %>

                    <%= for entry <- @uploads.property_images.entries do %>
                      <div style="font-size: 12px; color: #eab308; margin-bottom: 8px;">
                        Uploading {entry.client_name}... {entry.progress}%
                      </div>
                    <% end %>

                    <%= if staged_photos == [] and @uploads.property_images.entries == [] do %>
                      <div style={"text-align: center; padding: 10px 6px; font-size: 12px; color: #{@text_muted};"}>
                        Click <strong>+ Add Photo</strong>
                        above to attach extra room, kitchen, or balcony photos.
                      </div>
                    <% end %>

                    <%= if staged_photos != [] do %>
                      <div style="display: flex; flex-direction: column; gap: 10px;">
                        <%= for img <- staged_photos do %>
                          <div style={"padding: 10px; border-radius: 10px; border: 1px solid #{if @theme == "dark", do: "rgba(148,163,184,0.2)", else: "rgba(15,23,42,0.12)"}; background: #{if @theme == "dark", do: "rgba(30,41,59,0.65)", else: "#ffffff"}; display: flex; flex-direction: column; gap: 8px;"}>
                            <div style="display: flex; align-items: center; justify-content: space-between; gap: 10px;">
                              <div style="display: flex; align-items: center; gap: 10px; min-width: 0;">
                                <img
                                  src={img["image_url"]}
                                  alt={img["client_name"] || "Property photo"}
                                  style="width: 54px; height: 54px; object-fit: cover; border-radius: 8px; flex-shrink: 0;"
                                />
                                <div style="min-width: 0;">
                                  <div style="font-size: 12px; font-weight: 600; white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">
                                    {img["client_name"] || "Extra Photo"}
                                  </div>
                                  <div style="font-size: 11px; color: #34d399;">
                                    ✓ Ready in gallery
                                  </div>
                                </div>
                              </div>

                              <button
                                type="button"
                                phx-click="remove_staged_property_image"
                                phx-value-id={img["id"]}
                                style="background: transparent; border: none; color: #ef4444; font-size: 12px; font-weight: 700; cursor: pointer; padding: 4px 6px;"
                              >
                                Remove
                              </button>
                            </div>

                            <input
                              type="text"
                              name={"photo_meta[#{img["id"]}][label]"}
                              value={img["label"] || ""}
                              placeholder="Optional space tag (e.g. LIVING ROOM, BALCONY, EXTERIOR)"
                              style={@modal_input_style}
                            />

                            <textarea
                              name={"photo_meta[#{img["id"]}][note]"}
                              rows="2"
                              placeholder="Optional note — e.g. Floor-to-ceiling glass walls. Morning light floods the space at 7 AM."
                              style={@modal_input_style}
                            ><%= img["note"] || "" %></textarea>
                          </div>
                        <% end %>
                      </div>
                    <% end %>
                  </div>
                </div>

                <%!-- Submit Actions --%>
                <div style="display: flex; gap: 10px; margin-top: 6px;">
                  <button
                    type="submit"
                    name="action"
                    value="draft"
                    style={"flex: 1; padding: 11px; border-radius: 10px; border: 1px solid rgba(234,179,8,0.5); background: rgba(234,179,8,0.14); color: #{if @theme == "dark", do: "#fde047", else: "#854d0e"}; font-weight: 700; cursor: pointer;"}
                  >
                    💾 Save Draft
                  </button>
                  <button
                    type="submit"
                    name="action"
                    value="publish"
                    style="flex: 1; padding: 11px; border-radius: 10px; border: none; background: #eab308; color: #090e1a; font-weight: 700; cursor: pointer;"
                  >
                    🚀 Publish &amp; Add Units
                  </button>
                </div>
              </form>
            <% end %>

            <%= if @add_mode == "unit" do %>
              <% form = @unit_form || %{} %>
              <% current_purpose = form["purpose"] || "rent" %>
              <% staged_unit_images = Map.get(assigns, :staged_unit_images, []) %>

              <form
                phx-change="validate_unit"
                phx-submit="save_new_unit"
                style="display: flex; flex-direction: column; gap: 14px;"
              >
                <div>
                  <label style={@modal_label_style}>Select Existing Property</label>
                  <select name="unit[property_id]" style={@modal_input_style}>
                    <%= for p <- @properties do %>
                      <option
                        value={p.id}
                        selected={
                          to_string(p.id) ==
                            to_string(form["property_id"] || (@selected_prop && @selected_prop.id))
                        }
                      >
                        {p.title} ({p.location})
                      </option>
                    <% end %>
                  </select>
                </div>

                <div>
                  <label style={@modal_label_style}>Unit Name / Number</label>
                  <input
                    type="text"
                    name="unit[name]"
                    value={form["name"]}
                    placeholder="e.g. Unit C4 or Plot 12"
                    required
                    style={@modal_input_style}
                  />
                </div>

                <div>
                  <label style={@modal_label_style}>Unit Purpose / Type</label>
                  <div style="display: flex; flex-wrap: wrap; gap: 16px; padding-top: 4px;">
                    <label style="display: flex; align-items: center; gap: 6px; cursor: pointer;">
                      <input
                        type="radio"
                        name="unit[purpose]"
                        value="airbnb"
                        checked={current_purpose == "airbnb"}
                        required
                      />
                      <span>Airbnb</span>
                    </label>

                    <label style="display: flex; align-items: center; gap: 6px; cursor: pointer;">
                      <input
                        type="radio"
                        name="unit[purpose]"
                        value="rent"
                        checked={current_purpose == "rent"}
                      />
                      <span>Rental</span>
                    </label>

                    <label style="display: flex; align-items: center; gap: 6px; cursor: pointer;">
                      <input
                        type="radio"
                        name="unit[purpose]"
                        value="buy"
                        checked={current_purpose == "buy"}
                      />
                      <span>For Sale (Buy)</span>
                    </label>
                  </div>
                </div>

                <%= if current_purpose == "airbnb" do %>
                  <div class="od-modal-grid-2">
                    <div>
                      <label style={@modal_label_style}>Night Price (KSh)</label>
                      <input
                        type="number"
                        name="unit[night_price]"
                        value={form["night_price"]}
                        placeholder="e.g. 3500"
                        min="0"
                        required
                        style={@modal_input_style}
                      />
                    </div>
                    <div>
                      <label style={@modal_label_style}>Day Price (KSh)</label>
                      <input
                        type="number"
                        name="unit[day_price]"
                        value={form["day_price"]}
                        placeholder="e.g. 2500"
                        min="0"
                        style={@modal_input_style}
                      />
                    </div>
                  </div>
                <% end %>

                <%= if current_purpose == "rent" do %>
                  <div>
                    <label style={@modal_label_style}>Monthly Rent (KSh)</label>
                    <input
                      type="number"
                      name="unit[monthly_price]"
                      value={form["monthly_price"]}
                      placeholder="e.g. 25000"
                      min="0"
                      required
                      style={@modal_input_style}
                    />
                  </div>
                <% end %>

                <%= if current_purpose == "buy" do %>
                  <div>
                    <label style={@modal_label_style}>Sale Price (KSh)</label>
                    <input
                      type="number"
                      name="unit[sale_price]"
                      value={form["sale_price"]}
                      placeholder="e.g. 4500000"
                      min="0"
                      required
                      style={@modal_input_style}
                    />
                  </div>
                <% end %>

                <%= if current_purpose in ["airbnb", "rent"] do %>
                  <div>
                    <label style={@modal_label_style}>Included Amenities</label>
                    <div style="display: flex; flex-wrap: wrap; gap: 14px; padding-top: 4px;">
                      <label style="display: flex; align-items: center; gap: 6px; cursor: pointer;">
                        <input type="hidden" name="unit[wifi]" value="false" />
                        <input
                          type="checkbox"
                          name="unit[wifi]"
                          value="true"
                          checked={form["wifi"] in ["true", true]}
                        />
                        <span>Wi-Fi</span>
                      </label>

                      <label style="display: flex; align-items: center; gap: 6px; cursor: pointer;">
                        <input type="hidden" name="unit[tv]" value="false" />
                        <input
                          type="checkbox"
                          name="unit[tv]"
                          value="true"
                          checked={form["tv"] in ["true", true]}
                        />
                        <span>TV</span>
                      </label>

                      <label style="display: flex; align-items: center; gap: 6px; cursor: pointer;">
                        <input type="hidden" name="unit[music_system]" value="false" />
                        <input
                          type="checkbox"
                          name="unit[music_system]"
                          value="true"
                          checked={form["music_system"] in ["true", true]}
                        />
                        <span>Music System</span>
                      </label>
                    </div>
                  </div>
                <% end %>

                <div>
                  <label style={@modal_label_style}>
                    Unit Notes / Details (Water, Access, Features)
                  </label>
                  <textarea
                    name="unit[notes]"
                    rows="3"
                    placeholder="e.g. Borehole water available 24/7, balcony view, near main road..."
                    style={@modal_input_style}
                  >{form["notes"]}</textarea>
                </div>

                <div>
                  <div style="display: flex; align-items: center; justify-content: space-between; gap: 10px; margin-bottom: 8px;">
                    <label style={@modal_label_style}>Unit Photos & Space Notes (Up to 6)</label>
                    <label style="display: inline-flex; align-items: center; gap: 6px; padding: 8px 12px; border-radius: 8px; background: rgba(59,130,246,0.18); border: 1px solid rgba(96,165,250,0.4); color: #60a5fa; font-size: 12px; font-weight: 700; cursor: pointer;">
                      <span>+ Add Unit Photos</span>
                      <.live_file_input upload={@uploads.unit_images} style="display: none;" />
                    </label>
                  </div>

                  <%= for entry <- @uploads.unit_images.entries do %>
                    <div style="font-size: 12px; margin-bottom: 6px; opacity: 0.85;">
                      Uploading {entry.client_name}... {entry.progress}%
                    </div>
                  <% end %>

                  <%= if staged_unit_images != [] do %>
                    <div style="display: flex; flex-direction: column; gap: 10px; margin-top: 8px;">
                      <%= for {img, idx} <- Enum.with_index(staged_unit_images) do %>
                        <div style="display: grid; grid-template-columns: 72px 1fr auto; gap: 10px; align-items: start; padding: 10px; border-radius: 10px; background: rgba(15,23,42,0.45); border: 1px solid rgba(148,163,184,0.2);">
                          <img
                            src={img.url}
                            style="width: 72px; height: 72px; object-fit: cover; border-radius: 8px;"
                          />

                          <div style="display: flex; flex-direction: column; gap: 6px;">
                            <input
                              type="text"
                              value={img.label}
                              phx-blur="update_unit_photo_meta"
                              phx-value-index={idx}
                              phx-value-field="label"
                              name={"unit_photo_label_#{idx}"}
                              placeholder="Space label (e.g. Bedroom, Kitchen, Balcony)"
                              style={@modal_input_style}
                            />
                            <input
                              type="text"
                              value={img.note}
                              phx-blur="update_unit_photo_meta"
                              phx-value-index={idx}
                              phx-value-field="note"
                              name={"unit_photo_note_#{idx}"}
                              placeholder="Photo note (e.g. Ensuite bathroom with instant shower)"
                              style={@modal_input_style}
                            />
                          </div>

                          <button
                            type="button"
                            phx-click="remove_staged_unit_image"
                            phx-value-index={idx}
                            style="padding: 6px 9px; border-radius: 8px; border: none; background: rgba(239,68,68,0.18); color: #f87171; font-weight: 700; cursor: pointer;"
                          >
                            ✕
                          </button>
                        </div>
                      <% end %>
                    </div>
                  <% end %>
                </div>

                <button
                  type="submit"
                  style="margin-top: 6px; padding: 12px; border-radius: 10px; border: none; background: #eab308; color: #090e1a; font-weight: 700; cursor: pointer;"
                >
                  + Add Unit to Property
                </button>
              </form>
            <% end %>
          </div>
        </div>
      <% end %>
      
    <!-- MODAL 2: EDIT UNIT DETAILS -->
      <%= if @editing_unit do %>
        <div style="position: fixed; inset: 0; background: rgba(2,6,23,0.82); display: flex; align-items: center; justify-content: center; z-index: 70; padding: 16px;">
          <div style="width: 100%; max-width: 520px; max-height: 92vh; overflow-y: auto; background: #0f172a; border: 1px solid rgba(255,255,255,0.15); border-radius: 18px; padding: 22px; color: #f8fafc;">
            <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 14px;">
              <h3 style="margin: 0; font-size: 17px; font-weight: 800;">
                Edit Unit: {@editing_unit.unit.name}
              </h3>
              <button
                phx-click="close_modals"
                style="background: none; border: none; color: #94a3b8; font-size: 18px; cursor: pointer;"
              >
                ✕
              </button>
            </div>

            <form
              id={"edit-unit-form-#{@editing_unit.unit.id}"}
              phx-submit="update_unit_details"
              style="display: flex; flex-direction: column; gap: 12px;"
            >
              <input type="hidden" name="prop_id" value={@editing_unit.prop_id} />
              <input type="hidden" name="unit_id" value={@editing_unit.unit.id} />

              <div>
                <label style="display: block; font-size: 12px; color: #e2e8f0; margin-bottom: 4px;">
                  Unit Name
                </label>
                <input
                  type="text"
                  name="unit[name]"
                  value={@editing_unit.unit.name}
                  required
                  style="width: 100%; padding: 10px; border-radius: 8px; border: 1px solid rgba(255,255,255,0.15); background: #1e293b; color: #fff;"
                />
              </div>

              <div>
                <label style="display: block; font-size: 12px; color: #e2e8f0; margin-bottom: 4px;">
                  Unit purpose
                </label>
                <div style="padding: 10px; border-radius: 8px; border: 1px solid rgba(255,255,255,0.15); background: #1e293b; color: #e2e8f0;">
                  {unit_type_label(@editing_unit.unit.purpose)}
                </div>
              </div>

              <%= if @editing_unit.unit.purpose == "airbnb" do %>
                <div class="od-modal-grid-2">
                  <div>
                    <label style="display: block; font-size: 12px; color: #e2e8f0; margin-bottom: 4px;">
                      Night price (KSh)
                    </label>
                    <input
                      type="number"
                      name="unit[night_price]"
                      value={@editing_unit.unit.night_price}
                      min="0"
                      style="width: 100%; padding: 10px; border-radius: 8px; border: 1px solid rgba(255,255,255,0.15); background: #1e293b; color: #fff;"
                    />
                  </div>
                  <div>
                    <label style="display: block; font-size: 12px; color: #e2e8f0; margin-bottom: 4px;">
                      Day price (KSh)
                    </label>
                    <input
                      type="number"
                      name="unit[day_price]"
                      value={@editing_unit.unit.day_price}
                      min="0"
                      style="width: 100%; padding: 10px; border-radius: 8px; border: 1px solid rgba(255,255,255,0.15); background: #1e293b; color: #fff;"
                    />
                  </div>
                </div>
              <% end %>

              <%= if @editing_unit.unit.purpose == "rent" do %>
                <div>
                  <label style="display: block; font-size: 12px; color: #e2e8f0; margin-bottom: 4px;">
                    Monthly rent (KSh)
                  </label>
                  <input
                    type="number"
                    name="unit[monthly_price]"
                    value={@editing_unit.unit.monthly_price}
                    min="0"
                    style="width: 100%; padding: 10px; border-radius: 8px; border: 1px solid rgba(255,255,255,0.15); background: #1e293b; color: #fff;"
                  />
                </div>
              <% end %>

              <%= if @editing_unit.unit.purpose == "buy" do %>
                <div>
                  <label style="display: block; font-size: 12px; color: #e2e8f0; margin-bottom: 4px;">
                    Sale price (KSh)
                  </label>
                  <input
                    type="number"
                    name="unit[sale_price]"
                    value={@editing_unit.unit.sale_price}
                    min="0"
                    style="width: 100%; padding: 10px; border-radius: 8px; border: 1px solid rgba(255,255,255,0.15); background: #1e293b; color: #fff;"
                  />
                </div>
              <% end %>

              <div>
                <label style="display: block; font-size: 12px; color: #e2e8f0; margin-bottom: 4px;">
                  Unit notes
                </label>
                <textarea
                  name="unit[notes]"
                  rows="3"
                  style="width: 100%; padding: 10px; border-radius: 8px; border: 1px solid rgba(255,255,255,0.15); background: #1e293b; color: #fff;"
                >{@editing_unit.unit.notes}</textarea>
              </div>

              <div>
                <label style="display: block; font-size: 12px; color: #e2e8f0; margin-bottom: 4px;">
                  Status
                </label>
                <select
                  name="unit[status]"
                  style="width: 100%; padding: 10px; border-radius: 8px; border: 1px solid rgba(255,255,255,0.15); background: #1e293b; color: #fff;"
                >
                  <option
                    value="occupied"
                    selected={String.downcase(@editing_unit.unit.status || "") == "occupied"}
                  >
                    Occupied
                  </option>
                  <option
                    value="available"
                    selected={String.downcase(@editing_unit.unit.status || "") == "available"}
                  >
                    Available
                  </option>
                  <option
                    value="vacant"
                    selected={String.downcase(@editing_unit.unit.status || "") == "vacant"}
                  >
                    Vacant
                  </option>
                  <option
                    value="unavailable"
                    selected={String.downcase(@editing_unit.unit.status || "") == "unavailable"}
                  >
                    Unavailable
                  </option>
                </select>
              </div>

              <div>
                <label style="display: block; font-size: 12px; color: #e2e8f0; margin-bottom: 4px;">
                  Unavailable until (optional)
                </label>
                <input
                  type="date"
                  name="unit[unavailable_until]"
                  value={
                    if @editing_unit.unit.unavailable_until,
                      do: Date.to_iso8601(@editing_unit.unit.unavailable_until),
                      else: ""
                  }
                  style="width: 100%; padding: 10px; border-radius: 8px; border: 1px solid rgba(255,255,255,0.15); background: #1e293b; color: #fff;"
                />
              </div>

              <button
                type="submit"
                style="margin-top: 8px; padding: 11px; border-radius: 10px; border: none; background: #eab308; color: #090e1a; font-weight: 700; cursor: pointer;"
              >
                Save Changes
              </button>
            </form>
          </div>
        </div>
      <% end %>
      
    <!-- MODAL 3: UNIT INQUIRIES & BOOKINGS DRAWER -->
      <%= if @viewing_unit_inquiries do %>
        <div style="position: fixed; inset: 0; background: rgba(2,6,23,0.82); display: flex; align-items: center; justify-content: center; z-index: 70; padding: 16px;">
          <div style="width: 100%; max-width: 480px; background: #0f172a; border: 1px solid rgba(234,179,8,0.35); border-radius: 18px; padding: 22px; color: #f8fafc;">
            <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 12px;">
              <div>
                <h3 style="margin: 0; font-size: 17px; font-weight: 800;">
                  Inquiries for {@viewing_unit_inquiries.unit.name}
                </h3>
                <div style="font-size: 12px; color: #94a3b8;">
                  {@viewing_unit_inquiries.property_name} • {@viewing_unit_inquiries.unit.views} views ({@viewing_unit_inquiries.unit.avg_time} avg)
                </div>
              </div>
              <button
                phx-click="close_modals"
                style="background: none; border: none; color: #94a3b8; font-size: 18px; cursor: pointer;"
              >
                ✕
              </button>
            </div>

            <div style="display: flex; flex-direction: column; gap: 10px; margin-bottom: 16px;">
              <div style="padding: 12px; border-radius: 10px; background: rgba(255,255,255,0.04); border: 1px solid rgba(255,255,255,0.08);">
                <div style="font-weight: 700; font-size: 13px;">
                  Jane Wanjiru
                  <span style="color: #34d399; font-size: 11px;">• Tour Booking Request</span>
                </div>
                <p style="margin: 4px 0 0 0; font-size: 12px; color: #e2e8f0;">
                  "Is this unit still available for viewing this Saturday morning?"
                </p>
              </div>
              <div style="padding: 12px; border-radius: 10px; background: rgba(255,255,255,0.04); border: 1px solid rgba(255,255,255,0.08);">
                <div style="font-weight: 700; font-size: 13px;">
                  Samuel Kamau <span style="color: #60a5fa; font-size: 11px;">• Rent Inquiry</span>
                </div>
                <p style="margin: 4px 0 0 0; font-size: 12px; color: #e2e8f0;">
                  "Does the monthly rent include service charge and water?"
                </p>
              </div>
            </div>

            <button
              phx-click="close_modals"
              style="width: 100%; padding: 10px; border-radius: 10px; border: none; background: #eab308; color: #090e1a; font-weight: 700; cursor: pointer;"
            >
              Done
            </button>
          </div>
        </div>
      <% end %>
      
    <!-- MODAL 4: SEND PERSONALIZED RECOMMENDATION TO VIEWER -->
      <%= if @recommending_to do %>
        <div style="position: fixed; inset: 0; background: rgba(2,6,23,0.82); display: flex; align-items: center; justify-content: center; z-index: 70; padding: 16px;">
          <div style="width: 100%; max-width: 460px; background: #0f172a; border: 1px solid rgba(59,130,246,0.45); border-radius: 18px; padding: 22px; color: #f8fafc;">
            <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 12px;">
              <h3 style="margin: 0; font-size: 17px; font-weight: 800;">
                Send Recommendation to {@recommending_to.visitor}
              </h3>
              <button
                phx-click="close_modals"
                style="background: none; border: none; color: #94a3b8; font-size: 18px; cursor: pointer;"
              >
                ✕
              </button>
            </div>
            <p style="font-size: 12px; color: #94a3b8; margin: 0 0 12px 0;">
              Unit: <strong style="color: #fde047;">{@recommending_to.unit}</strong>
              at {@recommending_to.property}
            </p>
            <form
              phx-submit="send_recommendation"
              style="display: flex; flex-direction: column; gap: 12px;"
            >
              <textarea
                name="message"
                rows="4"
                style="width: 100%; padding: 10px; border-radius: 10px; border: 1px solid rgba(255,255,255,0.15); background: #1e293b; color: #fff; font-size: 13px;"
              ><%= @recommendation_message %></textarea>
              <button
                type="submit"
                style="padding: 11px; border-radius: 10px; border: none; background: #3b82f6; color: #fff; font-weight: 700; cursor: pointer;"
              >
                ✉️ Send Recommendation & Inquiry
              </button>
            </form>
          </div>
        </div>
      <% end %>

      <%= if @viewing_unit_image do %>
        <% selected_image =
          Enum.find(@viewing_unit_image.images, &(&1.id == @viewing_unit_image.selected_image_id)) %>
        <div
          role="dialog"
          aria-modal="true"
          aria-label={"Photos for #{@viewing_unit_image.unit_name}"}
          style="position: fixed; inset: 0; z-index: 90; display: flex; align-items: center; justify-content: center; padding: 18px; background: rgba(2,6,23,0.92); backdrop-filter: blur(8px);"
        >
          <div
            id="unit-image-manager"
            style="width: 100%; max-width: 1000px; max-height: 92vh; overflow-y: auto; border: 1px solid rgba(255,255,255,0.12); border-radius: 18px; background: #0f172a; color: #f8fafc; box-shadow: 0 30px 80px rgba(0,0,0,0.5);"
          >
            <div style="position: sticky; top: 0; z-index: 2; display: flex; align-items: center; justify-content: space-between; gap: 16px; padding: 16px 18px; background: #0f172a; border-bottom: 1px solid rgba(255,255,255,0.1);">
              <div style="min-width: 0;">
                <h2 style="margin: 0; font-size: 17px; font-weight: 800;">
                  {@viewing_unit_image.unit_name}
                </h2>
                <div style="margin-top: 3px; color: #94a3b8; font-size: 12px;">
                  <%= if @viewing_unit_image.editing do %>
                    Edit photo details
                  <% else %>
                    {length(@viewing_unit_image.images)} photos
                  <% end %>
                </div>
              </div>
              <div style="display: flex; align-items: center; gap: 8px; flex-shrink: 0;">
                <%= if @viewing_unit_image.editing do %>
                  <%= if length(@viewing_unit_image.images) < 6 do %>
                    <form id="unit-image-upload-form" phx-change="validate_unit_image_upload">
                      <label style="display: inline-flex; align-items: center; gap: 7px; padding: 9px 12px; border-radius: 9px; background: rgba(234,179,8,0.16); color: #fde047; font-size: 12px; font-weight: 700; cursor: pointer;">
                        <span>+ Add photo</span>
                        <.live_file_input upload={@uploads.unit_images} style="display: none;" />
                      </label>
                    </form>
                  <% else %>
                    <span style="color: #94a3b8; font-size: 11px;">6 photo limit reached</span>
                  <% end %>
                  <%= if selected_image do %>
                    <button
                      type="button"
                      phx-click="delete_unit_image"
                      phx-value-property_id={@viewing_unit_image.property_id}
                      phx-value-unit_id={@viewing_unit_image.unit_id}
                      phx-value-image_id={selected_image.id}
                      style="padding: 9px 12px; border: none; border-radius: 9px; background: rgba(239,68,68,0.14); color: #fca5a5; font-size: 12px; font-weight: 700; cursor: pointer;"
                    >
                      Delete
                    </button>
                  <% end %>
                  <button
                    type="button"
                    phx-click="cancel_unit_image_edit"
                    style="padding: 9px 12px; border: none; border-radius: 9px; background: rgba(255,255,255,0.08); color: #e2e8f0; font-size: 12px; font-weight: 700; cursor: pointer;"
                  >
                    Done
                  </button>
                <% else %>
                  <button
                    type="button"
                    phx-click="edit_unit_image"
                    style="padding: 9px 12px; border: none; border-radius: 9px; background: rgba(234,179,8,0.16); color: #fde047; font-size: 12px; font-weight: 700; cursor: pointer;"
                  >
                    {if selected_image, do: "Edit", else: "Add photos"}
                  </button>
                <% end %>
                <button
                  type="button"
                  phx-click="close_modals"
                  aria-label="Close photo viewer"
                  style="width: 38px; height: 38px; border: 1px solid rgba(255,255,255,0.14); border-radius: 50%; background: rgba(255,255,255,0.06); color: #fff; font-size: 20px; cursor: pointer;"
                >
                  ✕
                </button>
              </div>
            </div>

            <%= for entry <- @uploads.unit_images.entries do %>
              <div style="padding: 8px 18px; color: #cbd5e1; font-size: 12px;">
                Uploading {entry.client_name}... {entry.progress}%
              </div>
            <% end %>

            <div style="display: flex; flex-direction: column; gap: 18px; padding: 18px;">
              <%= if selected_image do %>
                <img
                  src={selected_image.url}
                  alt={selected_image.label || "Expanded unit photo"}
                  style="display: block; width: 100%; max-height: 62vh; object-fit: contain; background: #020617;"
                />

                <%= if @viewing_unit_image.editing do %>
                  <form
                    id={"unit-image-meta-#{selected_image.id}"}
                    phx-submit="save_unit_image_meta"
                    style="display: flex; flex-direction: column; gap: 12px;"
                  >
                    <input type="hidden" name="property_id" value={@viewing_unit_image.property_id} />
                    <input type="hidden" name="unit_id" value={@viewing_unit_image.unit_id} />
                    <input type="hidden" name="image_id" value={selected_image.id} />
                    <label style="display: flex; flex-direction: column; gap: 6px; color: #cbd5e1; font-size: 12px; font-weight: 700;">
                      Photo label
                      <input
                        type="text"
                        name="label"
                        value={selected_image.label}
                        placeholder="e.g. Living room"
                        style="width: 100%; padding: 10px 12px; border: 1px solid rgba(255,255,255,0.14); border-radius: 9px; background: rgba(255,255,255,0.05); color: #f8fafc;"
                      />
                    </label>
                    <label style="display: flex; flex-direction: column; gap: 6px; color: #cbd5e1; font-size: 12px; font-weight: 700;">
                      Photo notes <textarea
                        name="note"
                        rows="3"
                        placeholder="Add details about this room or view"
                        style="width: 100%; padding: 10px 12px; border: 1px solid rgba(255,255,255,0.14); border-radius: 9px; background: rgba(255,255,255,0.05); color: #f8fafc;"
                      >{selected_image.note}</textarea>
                    </label>
                    <button
                      type="submit"
                      style="align-self: flex-end; padding: 9px 13px; border: none; border-radius: 9px; background: #eab308; color: #090e1a; font-size: 12px; font-weight: 700; cursor: pointer;"
                    >
                      Save details
                    </button>
                  </form>
                <% else %>
                  <div style="display: flex; flex-direction: column; gap: 7px; padding: 0 2px;">
                    <%= if selected_image.label && String.trim(selected_image.label) != "" do %>
                      <h3 style="margin: 0; color: #f8fafc; font-size: 17px; font-weight: 700;">
                        {selected_image.label}
                      </h3>
                    <% end %>
                    <p style="margin: 0; color: #cbd5e1; font-size: 13px; line-height: 1.6; white-space: pre-wrap;">
                      <%= if selected_image.note && String.trim(selected_image.note) != "" do %>
                        {selected_image.note}
                      <% else %>
                        No notes for this photo.
                      <% end %>
                    </p>
                  </div>
                <% end %>
              <% else %>
                <div style="padding: 36px 18px; color: #cbd5e1; text-align: center;">
                  No unit photos yet.
                </div>
              <% end %>

              <%= if @viewing_unit_image.images != [] do %>
                <div
                  style="display: flex; gap: 10px; overflow-x: auto; padding: 3px 1px 8px;"
                  aria-label="Choose a unit photo"
                >
                  <%= for image <- @viewing_unit_image.images do %>
                    <button
                      id={"select-unit-image-#{image.id}"}
                      type="button"
                      phx-click="select_unit_image"
                      phx-value-image_id={image.id}
                      aria-label={"View #{image.label || "unit photo"}"}
                      aria-current={image.id == @viewing_unit_image.selected_image_id}
                      style="flex: 0 0 92px; width: 92px; height: 68px; padding: 0; overflow: hidden; border: none; border-radius: 8px; background: transparent; cursor: pointer;"
                    >
                      <img
                        src={image.url}
                        alt=""
                        style={"width: 100%; height: 100%; object-fit: cover; opacity: #{if(image.id == @viewing_unit_image.selected_image_id, do: "1", else: "0.62")};"}
                      />
                    </button>
                  <% end %>
                </div>
              <% end %>
            </div>
          </div>
        </div>
      <% end %>
    </div>
    """
  end
end
