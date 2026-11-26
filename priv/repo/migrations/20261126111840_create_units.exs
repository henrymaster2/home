defmodule Home.Repo.Migrations.CreateUnits do
  use Ecto.Migration

  def change do
    create table(:units) do
      add :name, :string, null: false
      add :purpose, :string, null: false
      add :night_price, :integer
      add :day_price, :integer
      add :monthly_price, :integer
      add :sale_price, :integer
      add :wifi, :boolean, default: false, null: false
      add :tv, :boolean, default: false, null: false
      add :music_system, :boolean, default: false, null: false
      add :status, :string, default: "Available", null: false
      add :unavailable_until, :date
      add :property_id, references(:properties, on_delete: :delete_all), null: false

      timestamps(type: :naive_datetime)
    end

    create index(:units, [:property_id])
  end
end
