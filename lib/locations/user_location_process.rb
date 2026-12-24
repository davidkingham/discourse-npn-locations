# frozen_string_literal: true

module ::Locations
  class UserLocationProcess
    # Brings the member's row on the map in line with the place they saved.
    def self.sync(user_id)
      stored, saved_at = field(user_id).pick(:value, :updated_at)
      place = Locations.parse_geo_location(stored)
      return delete(user_id) if place.blank?

      upsert(user_id, place, updated_at: saved_at) if Town.located?(place)
    end

    # Looks up the point of the member's town and puts it in their row. A place
    # that was saved with more than a town stays as it is.
    def self.locate(user)
      stored, saved_at = field(user.id).pick(:value, :updated_at)
      place = Locations.parse_geo_location(stored)
      town = Town.names(place)
      # SavedPlaces took the point away that could tell towns of the same name apart.
      return if town.nil? || place["level"] == Town::UNKNOWN
      return upsert(user.id, place, updated_at: saved_at) if Town.located?(place)

      result = Town.find(user, town, near: point_of(place))
      return upsert(user.id, town, locationtype: Town::UNKNOWN, latitude: 0, longitude: 0) if result.nil?

      located = Town.with_point(town, result)
      if place == town
        # Only if the member hasn't saved another place meanwhile.
        field(user.id).where(value: stored).update_all(
          value: located.to_json,
          updated_at: Time.zone.now,
        )
        return sync(user.id)
      end

      upsert(user.id, located, updated_at: saved_at)
    end

    # Members whose row doesn't have the point of the town in their place yet.
    def self.to_locate
      User
        .joins("JOIN user_custom_fields place ON place.user_id = users.id")
        .joins("LEFT JOIN locations_user town ON town.user_id = users.id")
        .where("place.name = ? AND place.value LIKE '%{%:%}%'", Town::FIELD)
        .where("place.value NOT LIKE ?", "%\"level\":\"#{Town::UNKNOWN}\"%")
        .where(<<~SQL, level: Town::LEVEL, unknown: Town::UNKNOWN, retry_at: 1.week.ago)
          town.id IS NULL
          OR town.locationtype IS NULL
          OR town.locationtype NOT IN (:level, :unknown)
          OR town.updated_at < place.updated_at
          OR (town.locationtype = :unknown AND town.updated_at < :retry_at)
        SQL
    end

    def self.field(user_id)
      UserCustomField.where(user_id: user_id, name: Town::FIELD)
    end
    private_class_method :field

    def self.point_of(place)
      point = place.values_at("lat", "lon").map { |value| Float(value, exception: false) }
      point if point.all?
    end
    private_class_method :point_of

    def self.upsert(user_id, place, attributes)
      ::Locations::UserLocation.upsert(
        {
          user_id: user_id,
          latitude: place["lat"],
          longitude: place["lon"],
          city: place["city"],
          state: place["state"],
          country: place["country"],
          countrycode: place["countrycode"],
          street: nil,
          district: nil,
          postalcode: nil,
          international_code: nil,
          locationtype: Town::LEVEL,
          boundingbox: nil,
          updated_at: Time.zone.now,
          **attributes,
        },
        on_duplicate: :update,
        unique_by: :user_id,
      )
    end
    private_class_method :upsert

    def self.delete(user_id)
      location = ::Locations::UserLocation.find_by(user_id: user_id)
      location.delete if location
      SavedPlaces.forget(user_id)
    end

    def self.search_users_from_user_location(user_id, distance)
      user_location = UserLocation.find_by(user_id: user_id)

      return [] if !user_location || !user_location.geocoded?

      user_location
        .nearbys(distance, units: :km, select_distance: false, select_bearing: false)
        .joins(:user)
        .pluck(:user_id)
    end

    def self.search_users_from_location(lat, lon, distance)
      return [] if lat.nil? || lon.nil?

      UserLocation
        .near(
          [lat.to_f, lon.to_f],
          distance.to_f,
          units: :km,
          select_distance: false,
          select_bearing: false,
        )
        .joins(:user)
        .pluck(:user_id)
    end

    def self.get_user_distance_from_location(user_id, lat, lon)
      user_location = UserLocation.find_by(user_id: user_id)

      return nil if !user_location || !user_location.geocoded?

      user_location.distance_to([lat, lon], :km)
    end

    def self.search_topics_from_user_location(user_id, distance)
      user_location = UserLocation.find_by(user_id: user_id)

      return [] if !user_location || !user_location.geocoded?

      TopicLocation
        .near(
          [user_location.latitude, user_location.longitude],
          distance,
          units: :km,
          select_distance: false,
          select_bearing: false,
        )
        .joins(:topic)
        .pluck(:topic_id)
    end

    def self.search_users_from_topic_location(topic_id, distance)
      topic_location = TopicLocation.find_by(user_id: topic_id)

      return [] if !topic_location || !topic_location.geocoded?

      UserLocation
        .near(
          [topic_location.latitude, topic_location.longitude],
          distance,
          units: :km,
          select_distance: false,
          select_bearing: false,
        )
        .joins(:user)
        .pluck(:user_id)
    end
  end
end
