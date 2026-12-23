# frozen_string_literal: true

module ::Locations
  # A member's saved place, kept at town level: the names of the town, state and
  # country, and the point that the map service gives for those names.
  class Town
    FIELD = "geo_location"
    NAMES = %w[city state country].freeze
    LEVEL = "town"

    # The names in a place, whatever else it holds. Nil when it has none.
    def self.names(place)
      place = Locations.parse_geo_location(place)
      return unless place.is_a?(Hash)

      kept =
        place
          .stringify_keys
          .slice(*NAMES, "countrycode")
          .select { |_, value| value.is_a?(String) && value.present? }
      address = kept.values_at(*NAMES).compact.join(", ")
      { "address" => address, **kept } if address.present?
    end

    # Whether the point in a place came from `with_point`.
    def self.located?(place)
      place = Locations.parse_geo_location(place)
      place.is_a?(Hash) && place["level"] == LEVEL
    end

    # What to store for a place that somebody saves. It has no point until
    # Jobs::LocateMemberTown has looked one up, unless the town is still the same.
    def self.to_store(place, stored)
      return place if place.blank? || place == stored

      town = names(place)
      return "" if town.nil?

      located?(stored) && names(stored) == town ? stored : town.to_json
    end

    def self.with_point(town, result)
      town.merge("lat" => result.latitude, "lon" => result.longitude, "level" => LEVEL)
    end

    # The map service's answer for a town, asked by name. Nil when it has none.
    def self.find(user, town)
      results =
        Geocode.search(user, { "query" => town["address"] })[:locations].select do |result|
          NAMES.all? do |name|
            town[name].nil? || town[name].casecmp?(result.public_send(name).to_s)
          end
        end

      # The town itself comes before a street or a park in it.
      first_name = town.values_at(*NAMES).compact.first
      results.find { |result| result.address.to_s.start_with?(first_name) } || results.first
    end
  end
end
