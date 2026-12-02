defmodule Home.Properties.Unit do
  use Ecto.Schema
  import Ecto.Changeset
  alias Home.Properties.UnitImage

  schema "units" do
    field :name, :string
    field :purpose, :string
    field :night_price, :integer
    field :day_price, :integer
    field :monthly_price, :integer
    field :sale_price, :integer
    field :wifi, :boolean, default: false
    field :tv, :boolean, default: false
    field :music_system, :boolean, default: false
    field :notes, :string
    field :status, :string, default: "Available"
    field :unavailable_until, :date

    belongs_to :property, Home.Properties.Property
    has_many :unit_images, Home.Properties.UnitImage

    timestamps(type: :utc_datetime)
  end

  @cast_fields [
    :name,
    :purpose,
    :night_price,
    :day_price,
    :monthly_price,
    :sale_price,
    :wifi,
    :tv,
    :music_system,
    :notes,
    :status,
    :unavailable_until,
    :property_id
  ]

  def changeset(unit, attrs) do
    unit
    |> cast(attrs, @cast_fields)
    |> validate_required([:name, :purpose, :property_id])
    |> validate_inclusion(:purpose, ["airbnb", "rent", "buy"])
    |> cast_assoc(:unit_images, with: &UnitImage.changeset/2)
    |> foreign_key_constraint(:property_id)
  end
end
