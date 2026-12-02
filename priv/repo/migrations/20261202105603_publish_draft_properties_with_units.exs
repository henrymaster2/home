defmodule Home.Repo.Migrations.PublishDraftPropertiesWithUnits do
  use Ecto.Migration

  def change do
    execute("""
    UPDATE properties
    SET listing_status = 'Available', status = 'Available'
    WHERE (listing_status = 'Draft' OR status = 'Draft')
      AND EXISTS (
        SELECT 1
        FROM units
        WHERE units.property_id = properties.id
      )
    """)
  end
end
