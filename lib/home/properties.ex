defmodule Home.Properties do
  @moduledoc """
  The Properties context.
  Handles Property containers, PropertyImages (cover + optional tagged story photos),
  Units, public tab filtering, and automatic property availability transitions.
  """

  import Ecto.Query, warn: false
  alias Ecto.Multi
  alias Home.Repo

  alias Home.Accounts.Scope
  alias Home.Properties.{Property, PropertyImage, Unit, UnitImage}

  # ============================================================================
  # PubSub Subscriptions & Broadcasts
  # ============================================================================

  @doc """
  Subscribes to scoped notifications about any property changes.

  Broadcasted messages:
    - {:created, %Property{}}
    - {:updated, %Property{}}
    - {:deleted, %Property{}}
  """
  def subscribe_properties(%Scope{} = scope) do
    Phoenix.PubSub.subscribe(Home.PubSub, "user:#{scope.user.id}:properties")
  end

  defp broadcast_property(%Scope{} = scope, message) do
    Phoenix.PubSub.broadcast(Home.PubSub, "user:#{scope.user.id}:properties", message)
  end

  @doc """
  Subscribes to scoped notifications about any property_image changes.

  Broadcasted messages:
    - {:created, %PropertyImage{}}
    - {:updated, %PropertyImage{}}
    - {:deleted, %PropertyImage{}}
  """
  def subscribe_property_images(%Scope{} = scope) do
    Phoenix.PubSub.subscribe(Home.PubSub, "user:#{scope.user.id}:property_images")
  end

  defp broadcast_property_image(%Scope{} = scope, message) do
    Phoenix.PubSub.broadcast(Home.PubSub, "user:#{scope.user.id}:property_images", message)
  end

  # ============================================================================
  # Scoped Property Queries & Mutations (Landlord Dashboard)
  # ============================================================================

  @doc """
  Returns all properties owned by the scoped landlord, with images and units preloaded.
  """
  def list_properties(%Scope{} = scope) do
    images_query =
      from(i in PropertyImage, order_by: [desc: i.is_cover, asc: i.position, asc: i.id])

    unit_images_query = from(i in UnitImage, order_by: [asc: i.position, asc: i.id])

    units_query =
      from(u in Unit,
        order_by: [asc: u.inserted_at, asc: u.id],
        preload: [unit_images: ^unit_images_query]
      )

    Property
    |> where([p], p.user_id == ^scope.user.id)
    |> order_by([p], desc: p.inserted_at)
    |> preload(property_images: ^images_query, units: ^units_query)
    |> Repo.all()
  end

  @doc """
  Gets a single property owned by the scoped landlord, with images and units preloaded.
  Raises `Ecto.NoResultsError` if not found or not owned by the user.
  """
  def get_property!(%Scope{} = scope, id) do
    images_query =
      from(i in PropertyImage, order_by: [desc: i.is_cover, asc: i.position, asc: i.id])

    unit_images_query = from(i in UnitImage, order_by: [asc: i.position, asc: i.id])

    units_query =
      from(u in Unit,
        order_by: [asc: u.inserted_at, asc: u.id],
        preload: [unit_images: ^unit_images_query]
      )

    Property
    |> where([p], p.id == ^id and p.user_id == ^scope.user.id)
    |> preload(property_images: ^images_query, units: ^units_query)
    |> Repo.one!()
  end

  @doc """
  Creates a property container without images.
  """
  def create_property(%Scope{} = scope, attrs) do
    with {:ok, property = %Property{}} <-
           %Property{}
           |> Property.changeset(attrs, scope)
           |> Repo.insert() do
      property = preload_property(property)
      broadcast_property(scope, {:created, property})
      {:ok, property}
    end
  end

  @doc """
  Atomically creates a Property container and its PropertyImage records
  (cover/background image + optional additional photos with optional labels & notes).
  """
  def create_property_with_images(%Scope{} = scope, property_attrs, images_attrs)
      when is_list(images_attrs) do
    normalized_property_attrs = stringify_keys(property_attrs)

    cover_url =
      images_attrs
      |> Enum.map(&stringify_keys/1)
      |> Enum.find_value(fn img ->
        if img["is_cover"] in [true, "true"], do: img["image_url"]
      end)

    normalized_property_attrs =
      if cover_url do
        Map.put(normalized_property_attrs, "cover_image_url", cover_url)
      else
        normalized_property_attrs
      end

    multi =
      Multi.new()
      |> Multi.insert(
        :property,
        Property.changeset(%Property{}, normalized_property_attrs, scope)
      )

    multi =
      images_attrs
      |> Enum.with_index()
      |> Enum.reduce(multi, fn {raw_img_attrs, idx}, acc ->
        img_attrs =
          raw_img_attrs
          |> stringify_keys()
          |> Map.put_new("position", idx)

        Multi.run(acc, {:image, idx}, fn repo, %{property: property} ->
          %PropertyImage{}
          |> PropertyImage.changeset(Map.put(img_attrs, "property_id", property.id), scope)
          |> repo.insert()
        end)
      end)

    case Repo.transaction(multi) do
      {:ok, %{property: property}} ->
        property = preload_property(property)
        broadcast_property(scope, {:created, property})
        {:ok, property}

      {:error, :property, changeset, _changes} ->
        {:error, changeset}

      {:error, _step, changeset, _changes} ->
        {:error, changeset}
    end
  end

  @doc """
  Updates a property owned by the scoped landlord.
  """
  def update_property(%Scope{} = scope, %Property{} = property, attrs) do
    true = property.user_id == scope.user.id

    with {:ok, property = %Property{}} <-
           property
           |> Property.changeset(attrs, scope)
           |> Repo.update() do
      property = preload_property(property)
      broadcast_property(scope, {:updated, property})
      {:ok, property}
    end
  end

  @doc """
  Publishes a Draft property. Automatically sets status to "Available" if it already
  has at least one unit, or "Pending Units" if no units exist yet.
  """
  def publish_property(%Scope{} = scope, %Property{} = property) do
    true = property.user_id == scope.user.id

    unit_count =
      Unit
      |> where([u], u.property_id == ^property.id)
      |> Repo.aggregate(:count, :id)

    target_status = if unit_count > 0, do: "Available", else: "Pending Units"

    update_property(scope, property, %{
      "listing_status" => target_status,
      "status" => target_status
    })
  end

  @doc """
  Deletes a property owned by the scoped landlord.
  """
  def delete_property(%Scope{} = scope, %Property{} = property) do
    true = property.user_id == scope.user.id

    with {:ok, property = %Property{}} <- Repo.delete(property) do
      broadcast_property(scope, {:deleted, property})
      {:ok, property}
    end
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking property changes.
  """
  def change_property(%Scope{} = scope, %Property{} = property, attrs \\ %{}) do
    true = property.user_id == scope.user.id
    Property.changeset(property, attrs, scope)
  end

  # ============================================================================
  # Public Home Index Queries (Airbnb / Rent / Buy Tabs)
  # ============================================================================

  @doc """
  Returns all publicly available properties (status == "Available" and at least 1 unit).
  """
  def list_public_properties do
    images_query =
      from(i in PropertyImage, order_by: [desc: i.is_cover, asc: i.position, asc: i.id])

    units_query = from(u in Unit, order_by: [asc: u.inserted_at, asc: u.id])

    has_units_subquery =
      from(u in Unit, where: u.property_id == parent_as(:property).id)

    Property
    |> from(as: :property)
    |> where([property: p], p.listing_status == "Available")
    |> where([property: _p], exists(has_units_subquery))
    |> order_by([property: p], desc: p.inserted_at)
    |> preload(property_images: ^images_query, units: ^units_query)
    |> Repo.all()
  end

  def list_public_properties_by_tab(tab) do
    purpose = to_string(tab)

    images_query =
      from(i in PropertyImage, order_by: [desc: i.is_cover, asc: i.position, asc: i.id])

    unit_images_query = from(i in UnitImage, order_by: [asc: i.position, asc: i.id])

    units_query =
      from(u in Unit,
        where: u.purpose == ^purpose,
        order_by: [asc: u.inserted_at, asc: u.id],
        preload: [unit_images: ^unit_images_query]
      )

    has_purpose_unit_subquery =
      from(u in Unit,
        where: u.property_id == parent_as(:property).id and u.purpose == ^purpose
      )

    base_query =
      Property
      |> from(as: :property)
      |> where([property: p], p.listing_status == "Available")
      |> where([property: _p], exists(has_purpose_unit_subquery))

    filtered_query =
      case purpose do
        "airbnb" -> where(base_query, [property: p], p.is_airbnb == true)
        "rent" -> where(base_query, [property: p], p.is_rent == true)
        "buy" -> where(base_query, [property: p], p.is_buy == true)
        _ -> where(base_query, [property: _p], false)
      end

    filtered_query
    |> order_by([property: p], desc: p.inserted_at)
    |> preload(property_images: ^images_query, units: ^units_query)
    |> Repo.all()
  end

  @doc """
  Fetches a single publicly available property with preloaded images and units.
  """
  def get_public_property!(id) do
    images_query =
      from(i in PropertyImage, order_by: [desc: i.is_cover, asc: i.position, asc: i.id])

    units_query = from(u in Unit, order_by: [asc: u.inserted_at, asc: u.id])

    Property
    |> where([p], p.id == ^id and p.listing_status == "Available")
    |> preload(property_images: ^images_query, units: ^units_query)
    |> Repo.one!()
  end

  # ============================================================================
  # Scoped PropertyImage Queries & Mutations
  # ============================================================================

  def list_property_images(%Scope{} = scope) do
    PropertyImage
    |> where([i], i.user_id == ^scope.user.id)
    |> order_by([i], desc: i.is_cover, asc: i.position, asc: i.id)
    |> Repo.all()
  end

  def get_property_image!(%Scope{} = scope, id) do
    Repo.get_by!(PropertyImage, id: id, user_id: scope.user.id)
  end

  def create_property_image(%Scope{} = scope, attrs) do
    with {:ok, property_image = %PropertyImage{}} <-
           %PropertyImage{}
           |> PropertyImage.changeset(attrs, scope)
           |> Repo.insert() do
      broadcast_property_image(scope, {:created, property_image})
      {:ok, property_image}
    end
  end

  def update_property_image(%Scope{} = scope, %PropertyImage{} = property_image, attrs) do
    true = property_image.user_id == scope.user.id

    with {:ok, property_image = %PropertyImage{}} <-
           property_image
           |> PropertyImage.changeset(attrs, scope)
           |> Repo.update() do
      broadcast_property_image(scope, {:updated, property_image})
      {:ok, property_image}
    end
  end

  def delete_property_image(%Scope{} = scope, %PropertyImage{} = property_image) do
    true = property_image.user_id == scope.user.id

    with {:ok, property_image = %PropertyImage{}} <- Repo.delete(property_image) do
      broadcast_property_image(scope, {:deleted, property_image})
      {:ok, property_image}
    end
  end

  def change_property_image(%Scope{} = scope, %PropertyImage{} = property_image, attrs \\ %{}) do
    true = property_image.user_id == scope.user.id
    PropertyImage.changeset(property_image, attrs, scope)
  end

  # ============================================================================
  # Scoped Unit Queries & Mutations (With Auto-Availability Sync)
  # ============================================================================

  @doc """
  Lists all units belonging to a landlord's property.
  """
  def list_units(%Scope{} = scope, %Property{} = property) do
    true = property.user_id == scope.user.id

    Unit
    |> where([u], u.property_id == ^property.id)
    |> order_by([u], asc: u.inserted_at, asc: u.id)
    |> Repo.all()
  end

  @doc """
  Gets a single unit belonging to a landlord's property.
  """
  def get_unit!(%Scope{} = scope, %Property{} = property, unit_id) do
    true = property.user_id == scope.user.id
    Repo.get_by!(Unit, id: unit_id, property_id: property.id)
  end

  @doc """
  Creates a unit inside a property and automatically updates the parent property's
  availability to "Available" once its first unit is added.
  """
  def create_unit(%Scope{} = scope, %Property{} = property, attrs) do
    true = property.user_id == scope.user.id

    unit_attrs =
      attrs
      |> stringify_keys()
      |> Map.put("property_id", property.id)

    Multi.new()
    |> Multi.insert(:unit, Unit.changeset(%Unit{}, unit_attrs))
    |> Multi.run(:sync_property, fn repo, _changes ->
      sync_property_availability(repo, property)
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{unit: unit, sync_property: updated_property}} ->
        updated_property = preload_property(updated_property)
        broadcast_property(scope, {:updated, updated_property})
        {:ok, unit}

      {:error, :unit, changeset, _changes} ->
        {:error, changeset}

      {:error, _step, reason, _changes} ->
        {:error, reason}
    end
  end

  @doc """
  Updates an existing unit inside a landlord's property and syncs parent property availability.
  """
  def update_unit(%Scope{} = scope, %Property{} = property, %Unit{} = unit, attrs) do
    true = property.user_id == scope.user.id and unit.property_id == property.id

    Multi.new()
    |> Multi.update(:unit, Unit.changeset(unit, attrs))
    |> Multi.run(:sync_property, fn repo, _changes ->
      sync_property_availability(repo, property)
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{unit: unit, sync_property: updated_property}} ->
        updated_property = preload_property(updated_property)
        broadcast_property(scope, {:updated, updated_property})
        {:ok, unit}

      {:error, :unit, changeset, _changes} ->
        {:error, changeset}

      {:error, _step, reason, _changes} ->
        {:error, reason}
    end
  end

  @doc """
  Deletes a unit from a landlord's property and reverts property status to "Pending Units"
  if zero units remain.
  """
  def delete_unit(%Scope{} = scope, %Property{} = property, %Unit{} = unit) do
    true = property.user_id == scope.user.id and unit.property_id == property.id

    Multi.new()
    |> Multi.delete(:unit, unit)
    |> Multi.run(:sync_property, fn repo, _changes ->
      sync_property_availability(repo, property)
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{unit: unit, sync_property: updated_property}} ->
        updated_property = preload_property(updated_property)
        broadcast_property(scope, {:updated, updated_property})
        {:ok, unit}

      {:error, :unit, changeset, _changes} ->
        {:error, changeset}

      {:error, _step, reason, _changes} ->
        {:error, reason}
    end
  end

  @doc """
  Creates a unit image for a unit owned by the scoped landlord.
  """
  def create_unit_image(%Scope{} = scope, property_id, unit_id, attrs) do
    with %Property{} = property <-
           Repo.get_by(Property, id: property_id, user_id: scope.user.id),
         %Unit{} = unit <- Repo.get_by(Unit, id: unit_id, property_id: property.id) do
      changeset =
        %UnitImage{}
        |> UnitImage.changeset(attrs)
        |> Ecto.Changeset.put_assoc(:unit, unit)

      case Repo.insert(changeset) do
        {:ok, image} ->
          broadcast_property(scope, {:updated, preload_property(property)})
          {:ok, image}

        {:error, changeset} ->
          {:error, changeset}
      end
    else
      nil -> {:error, :not_found}
    end
  end

  @doc """
  Updates a unit image for a unit owned by the scoped landlord.
  """
  def update_unit_image(%Scope{} = scope, property_id, unit_id, image_id, attrs) do
    with %Property{} = property <-
           Repo.get_by(Property, id: property_id, user_id: scope.user.id),
         %Unit{} = unit <- Repo.get_by(Unit, id: unit_id, property_id: property.id),
         %UnitImage{} = image <- Repo.get_by(UnitImage, id: image_id, unit_id: unit.id) do
      case image |> UnitImage.changeset(attrs) |> Repo.update() do
        {:ok, image} ->
          broadcast_property(scope, {:updated, preload_property(property)})
          {:ok, image}

        {:error, changeset} ->
          {:error, changeset}
      end
    else
      nil -> {:error, :not_found}
    end
  end

  @doc """
  Deletes a unit image for a unit owned by the scoped landlord.
  """
  def delete_unit_image(%Scope{} = scope, property_id, unit_id, image_id) do
    with %Property{} = property <-
           Repo.get_by(Property, id: property_id, user_id: scope.user.id),
         %Unit{} = unit <- Repo.get_by(Unit, id: unit_id, property_id: property.id),
         %UnitImage{} = image <- Repo.get_by(UnitImage, id: image_id, unit_id: unit.id) do
      case Repo.delete(image) do
        {:ok, image} ->
          broadcast_property(scope, {:updated, preload_property(property)})
          {:ok, image}

        {:error, changeset} ->
          {:error, changeset}
      end
    else
      nil -> {:error, :not_found}
    end
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking unit changes.
  """
  def change_unit(%Unit{} = unit, attrs \\ %{}) do
    Unit.changeset(unit, attrs)
  end

  # ============================================================================
  # Private Helpers
  # ============================================================================

  defp sync_property_availability(repo, %Property{} = property) do
    unit_count =
      Unit
      |> where([u], u.property_id == ^property.id)
      |> repo.aggregate(:count, :id)

    new_status =
      cond do
        unit_count > 0 -> "Available"
        property.listing_status == "Draft" -> "Draft"
        true -> "Pending Units"
      end

    property
    |> Ecto.Changeset.change(%{listing_status: new_status, status: new_status})
    |> repo.update()
  end

  defp preload_property(%Property{} = property) do
    images_query =
      from(i in PropertyImage, order_by: [desc: i.is_cover, asc: i.position, asc: i.id])

    unit_images_query = from(i in UnitImage, order_by: [asc: i.position, asc: i.id])

    units_query =
      from(u in Unit,
        order_by: [asc: u.inserted_at, asc: u.id],
        preload: [unit_images: ^unit_images_query]
      )

    Repo.preload(property, [property_images: images_query, units: units_query], force: true)
  end

  defp stringify_keys(map) when is_map(map) do
    for {k, v} <- map, into: %{}, do: {to_string(k), v}
  end
end
