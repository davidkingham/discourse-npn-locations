# frozen_string_literal: true

class CreateLocationsPlaceCopies < ActiveRecord::Migration[7.0]
  def change
    create_table :locations_place_copies do |t|
      t.integer :user_id, null: false, index: true
      # In user_custom_fields. Empty for a copy of a row on the map.
      t.bigint :place_id, index: { unique: true }
      t.text :place_before
      t.text :place_after
      t.jsonb :map_row
      t.datetime :created_at, null: false
    end
  end
end
