defmodule Home.Repo.Migrations.CreateProperties do
  use Ecto.Migration

  def change do
    create table(:properties) do
      add :title, :string
      add :location, :string
      add :tier, :string
      add :status, :string
      add :management_status, :string, default: "Active", null: false
      add :listing_status, :string, default: "Pending Units", null: false
      add :is_airbnb, :boolean, default: false, null: false
      add :is_rent, :boolean, default: false, null: false
      add :is_buy, :boolean, default: false, null: false
      add :cover_image_url, :string
      add :user_id, references(:users, on_delete: :delete_all)

      timestamps(type: :utc_datetime)
    end

    create index(:properties, [:user_id])
  end
end
