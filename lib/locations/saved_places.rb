# frozen_string_literal: true

module ::Locations
  # Places that were saved before Town.to_store kept them at town level. While
  # `location_shorten_saved_places` is on, they're brought down to the town too.
  # When it's turned off again, they're put back, as long as the copies are kept.
  class SavedPlaces
    KEEP_COPIES = 30.days

    # Safe to run again and again: it only picks up what is left to do.
    def self.sync
      return put_back if !SiteSetting.location_shorten_saved_places

      # Also when the plugin is switched off.
      forget_copies
      shorten if SiteSetting.location_enabled
    end

    # A member who picks another place, clears it or leaves doesn't want the old
    # one kept.
    def self.forget(user_id)
      PlaceCopy.where(user_id: user_id).delete_all
    end

    def self.shorten
      failed = []
      to_shorten.find_each do |place|
        shorten_one(place)
      rescue StandardError => e
        # One place mustn't hold up the rest. The message could hold the place.
        failed << e.class.name
      end
      Rails.logger.warn("Saved places weren't shortened: #{failed.tally}") if failed.present?

      delete_cleared_from_map
    end
    private_class_method :shorten

    # Places whose town has been looked up, by Jobs::LocateMemberTowns.
    def self.to_shorten
      UserCustomField
        .where(name: Town::FIELD)
        .where("value NOT LIKE '%\"level\":%'")
        .joins("JOIN locations_user town ON town.user_id = user_custom_fields.user_id")
        .where("town.updated_at >= user_custom_fields.updated_at")
        .where("town.locationtype IN (?)", [Town::LEVEL, Town::UNKNOWN])
    end
    private_class_method :to_shorten

    def self.shorten_one(place)
      before = place.value
      after = shortened(place.user_id, before)
      return if after.nil?

      PlaceCopy.transaction do
        # Only if the member hasn't saved another place meanwhile.
        changed = UserCustomField.where(id: place.id, value: before).update_all(value: after)
        if changed == 1
          PlaceCopy.create!(
            user_id: place.user_id,
            place_id: place.id,
            place_before: before,
            place_after: after,
          )
        end
      end
    end
    private_class_method :shorten_one

    # Nil when there's nothing to take away, or no name to keep.
    def self.shortened(user_id, value)
      town = Town.names(value)
      return if town.nil? || Locations.parse_geo_location(value) == town

      on_map = UserLocation.find_by(user_id: user_id)&.to_town
      if Town.names(on_map) == town
        town.merge(on_map.slice("lat", "lon"), "level" => Town::LEVEL).to_json
      else
        town.merge("level" => Town::UNKNOWN).to_json
      end
    end
    private_class_method :shortened

    # Members who cleared their place could keep a row on the map.
    def self.delete_cleared_from_map
      DB.exec(<<~SQL, field: Town::FIELD)
        WITH cleared AS (
          DELETE FROM locations_user
          WHERE NOT EXISTS (
            SELECT 1
            FROM user_custom_fields place
            WHERE place.user_id = locations_user.user_id
              AND place.name = :field
              AND place.value LIKE '%{%:%}%'
          )
          RETURNING *
        )
        INSERT INTO locations_place_copies (user_id, map_row, created_at)
        SELECT user_id, to_jsonb(cleared), now()
        FROM cleared
      SQL
    end
    private_class_method :delete_cleared_from_map

    def self.put_back
      PlaceCopy.transaction do
        DB.exec(<<~SQL, field: Town::FIELD)
          UPDATE user_custom_fields place
          SET value = copy.place_before
          FROM locations_place_copies copy
          WHERE place.id = copy.place_id
            AND place.name = :field
            AND place.value = copy.place_after
        SQL
        DB.exec(<<~SQL)
          INSERT INTO locations_user
          SELECT map_row.*
          FROM locations_place_copies copy
          JOIN users ON users.id = copy.user_id,
            jsonb_populate_record(NULL::locations_user, copy.map_row) map_row
          WHERE copy.map_row IS NOT NULL
          ON CONFLICT DO NOTHING
        SQL
        PlaceCopy.delete_all
      end
    end
    private_class_method :put_back

    # Copies that are old, or whose member or place has changed or gone.
    def self.forget_copies
      PlaceCopy.where(created_at: ..KEEP_COPIES.ago).delete_all
      DB.exec(<<~SQL, field: Town::FIELD)
        DELETE FROM locations_place_copies copy
        WHERE NOT EXISTS (SELECT 1 FROM users WHERE users.id = copy.user_id)
          OR (
            copy.place_id IS NOT NULL
            AND NOT EXISTS (
              SELECT 1
              FROM user_custom_fields place
              WHERE place.id = copy.place_id
                AND place.name = :field
                AND place.value = copy.place_after
            )
          )
      SQL
    end
    private_class_method :forget_copies
  end
end
