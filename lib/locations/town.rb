# frozen_string_literal: true

module ::Locations
  # A member's saved place, kept at town level: the names of the town, state and
  # country, and the point that the map service gives for those names.
  class Town
    FIELD = "geo_location"
    NAMES = %w[city state country].freeze
    LEVEL = "town"
    # The map service doesn't know the town.
    UNKNOWN = "unknown"

    # The names in a place, whatever else it holds. Nil when it has none.
    def self.names(place)
      place = Locations.parse_geo_location(place)
      return unless place.is_a?(Hash)

      kept =
        place
          .stringify_keys
          .slice(*NAMES, "countrycode")
          .select { |_, value| text?(value) && value.present? }
      address = kept.values_at(*NAMES).compact.join(", ")
      { "address" => address, **kept } if address.present?
    end

    # A name that the database can hold.
    def self.text?(value)
      value.is_a?(String) && value.valid_encoding? && value.exclude?("\u0000")
    end
    private_class_method :text?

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

    # What `guardian` may see of a member's place, whatever is stored: the names,
    # and the point if it's the town's.
    def self.shown(user, guardian, point: true)
      return if user.nil? || !shown_to?(guardian)
      # In a list that was loaded without the places.
      return if user.custom_fields_preloaded? && !user.custom_field_preloaded?(FIELD)

      stored = user.custom_fields[FIELD]
      town = names(stored)
      return town if town.nil? || !point

      place = Locations.parse_geo_location(stored)
      place = user.location_town&.to_town if !located?(place)
      names(place) == town ? town.merge(place.slice("lat", "lon")) : town
    end

    # Guests see no places, unless an admin turns that on.
    def self.shown_to?(guardian)
      guardian&.authenticated? || SiteSetting.location_users_visible_to_guests
    end

    # The map service's answer for a town, asked by name. Nil when it has none.
    # `near` is the point of an old place. Several towns can have the same names,
    # and the closest one is meant. It also helps when the names were in another
    # language: a town by that name close to it counts too.
    def self.find(user, town, near: nil)
      results = Geocode.search(user, { "query" => town["address"] })[:locations].to_a
      results = results.select { |result| close?(near, result) } if near && town["city"]

      # The town itself comes before a street or a park in it.
      first_name = town.values_at(*NAMES).compact.first
      towns, others = results.partition { |result| named?(first_name, result) }
      towns = towns.sort_by { |result| distance(near, result) } if near

      (towns + others).find { |result| same_names?(town, result) } ||
        towns.find { |result| near && close?(near, result) }
    end

    def self.named?(name, result)
      result.address.to_s.split(",").first.to_s.strip.casecmp?(name)
    end
    private_class_method :named?

    def self.same_names?(town, result)
      NAMES.all? { |name| town[name].nil? || town[name].casecmp?(result.public_send(name).to_s) }
    end
    private_class_method :same_names?

    def self.close?(point, result)
      distance(point, result) < 50
    end
    private_class_method :close?

    def self.distance(point, result)
      Geocoder::Calculations.distance_between(point, result.coordinates, units: :km)
    end
    private_class_method :distance
  end
end
