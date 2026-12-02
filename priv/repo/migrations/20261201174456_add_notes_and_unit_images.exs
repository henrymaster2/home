defmodule Home.Repo.Migrations.AddNotesAndUnitImages do
  use Ecto.Migration

  def change do
    alter table(:units) do
      add :notes, :text
    end

    create table(:unit_images) do
      add :image_url, :string, null: false
      add :label, :string
      add :note, :string
      add :position, :integer, default: 0, null: false
      add :unit_id, references(:units, on_delete: :delete_all), null: false

      timestamps(type: :naive_datetime)
    end

    create index(:unit_images, [:unit_id])
  end
end
