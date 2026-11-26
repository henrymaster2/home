defmodule Home.Repo.Migrations.CreatePropertyImages do
  use Ecto.Migration

  def change do
    create table(:property_images) do
      add :image_url, :string
      add :label, :string
      add :note, :text
      add :is_cover, :boolean, default: false, null: false
      add :position, :integer, default: 0, null: false
      add :property_id, references(:properties, on_delete: :delete_all)
      add :user_id, references(:users, on_delete: :delete_all)

      timestamps(type: :utc_datetime)
    end

    create index(:property_images, [:user_id])
    create index(:property_images, [:property_id])
  end
end
