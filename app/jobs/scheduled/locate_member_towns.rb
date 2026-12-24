# frozen_string_literal: true

module Jobs
  # Finds the points of the towns in places that were saved before the plugin
  # looked them up, and in ones that Jobs::LocateMemberTown gave up on.
  class LocateMemberTowns < ::Jobs::Scheduled
    every 10.minutes

    LIMIT = 200
    MAX_ERRORS = 3

    def execute(_args)
      locate if SiteSetting.location_enabled
      ::Locations::SavedPlaces.sync
    end

    private

    def locate
      errors = 0
      # In a random order, so that one the map service refuses can't hold up the rest.
      ::Locations::UserLocationProcess
        .to_locate
        .order("RANDOM()")
        .limit(LIMIT)
        .each do |user|
          ::Locations::UserLocationProcess.locate(user)
        rescue GeocoderError => e
          errors += 1
          if errors == MAX_ERRORS
            Rails.logger.warn("Members' towns weren't all found on the map: #{e.message}")
            break
          end
        rescue StandardError => e
          # One place mustn't hold up the rest. The message could hold the place.
          Rails.logger.warn("A member's town wasn't found on the map: #{e.class}")
        end
    end
  end
end
