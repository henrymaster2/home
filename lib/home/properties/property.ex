defmodule Home.Properties.Property do
  use Ecto.Schema
  import Ecto.Changeset

  schema "properties" do
    field :title, :string
    field :location, :string
    field :tier, :string, default: "Normal"
    field :status, :string, default: "Pending Units"
    field :management_status, :string, default: "Active"
    field :listing_status, :string, default: "Pending Units"
    field :is_airbnb, :boolean, default: false
    field :is_rent, :boolean, default: false
    field :is_buy, :boolean, default: false
    field :cover_image_url, :string

    belongs_to :user, Home.Accounts.User
    has_many :property_images, Home.Properties.PropertyImage
    has_many :units, Home.Properties.Unit

    timestamps(type: :utc_datetime)
  end

  @cast_fields [
    :title,
    :location,
    :tier,
    :status,
    :management_status,
    :listing_status,
    :is_airbnb,
    :is_rent,
    :is_buy,
    :cover_image_url
  ]

  def changeset(property, attrs) do
    attrs = normalize_attrs(attrs)

    property
    |> cast(attrs, @cast_fields)
    |> validate_required([:title, :location])
  end

  def changeset(property, attrs, scope) do
    property
    |> changeset(attrs)
    |> put_change(:user_id, scope.user.id)
  end

  defp normalize_attrs(attrs) when is_map(attrs) do
    string_attrs =
      for {k, v} <- attrs, into: %{} do
        {to_string(k), v}
      end

    string_attrs =
      if Map.has_key?(string_attrs, "title") do
        string_attrs
      else
        Map.put(string_attrs, "title", string_attrs["name"])
      end

    purposes =
      case Map.get(string_attrs, "purposes") do
        list when is_list(list) -> list
        _ -> nil
      end

    string_attrs =
      if is_list(purposes) do
        string_attrs
        |> Map.put_new("is_airbnb", "airbnb" in purposes)
        |> Map.put_new("is_rent", "rent" in purposes)
        |> Map.put_new("is_buy", "buy" in purposes)
      else
        string_attrs
      end

    case string_attrs["submit_action"] || string_attrs["action"] do
      "draft" ->
        string_attrs
        |> Map.put_new("listing_status", "Draft")
        |> Map.put_new("status", "Draft")

      "publish" ->
        string_attrs
        |> Map.put_new("listing_status", "Pending Units")
        |> Map.put_new("status", "Pending Units")

      _ ->
        string_attrs
    end
  end

  defp normalize_attrs(attrs), do: attrs
end
