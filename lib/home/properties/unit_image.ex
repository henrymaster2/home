defmodule Home.Properties.UnitImage do
  use Ecto.Schema
  import Ecto.Changeset

  schema "unit_images" do
    field :image_url, :string
    field :label, :string
    field :note, :string
    field :position, :integer, default: 0

    belongs_to :unit, Home.Properties.Unit

    timestamps(type: :naive_datetime)
  end

  def changeset(unit_image, attrs) do
    unit_image
    |> cast(attrs, [:image_url, :label, :note, :position])
    |> validate_required([:image_url])
  end
end
