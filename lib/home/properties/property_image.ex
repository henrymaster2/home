defmodule Home.Properties.PropertyImage do
  use Ecto.Schema
  import Ecto.Changeset

  schema "property_images" do
    field :image_url, :string
    field :label, :string
    field :note, :string
    field :is_cover, :boolean, default: false
    field :position, :integer, default: 0

    belongs_to :user, Home.Accounts.User
    belongs_to :property, Home.Properties.Property

    timestamps(type: :utc_datetime)
  end

  def changeset(property_image, attrs) do
    property_image
    |> cast(attrs, [:image_url, :label, :note, :is_cover, :position, :property_id])
    |> validate_required([:image_url])
  end

  def changeset(property_image, attrs, scope) do
    property_image
    |> changeset(attrs)
    |> put_change(:user_id, scope.user.id)
  end
end
