# frozen_string_literal: true

module ::Locations
  class UserLocationProcess

    # Brings the member's row on the map in line with the place they saved.
    def self.sync(user_id)
      place = Locations.parse_geo_location(
        UserCustomField.where(user_id: user_id, name: Town::FIELD).pick(:value)
      )
      return delete(user_id) if place.blank?
      return unless Town.located?(place)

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
          boundingbox: nil
        },
        on_duplicate: :update,
        unique_by: :user_id
      )
    end

    def self.delete(user_id)
      location = ::Locations::UserLocation.find_by(user_id: user_id)
      location.delete if location
    end

    def self.search_users_from_user_location(user_id, distance)
      user_location = UserLocation.find_by(user_id: user_id)

      return [] if !user_location || !user_location.geocoded?

      user_location.nearbys(distance, units: :km, select_distance: false, select_bearing: false).joins(:user).pluck(:user_id)
    end

    def self.search_users_from_location(lat, lon, distance)

      return [] if lat.nil? || lon.nil?

      UserLocation.near([lat.to_f, lon.to_f], distance.to_f, units: :km, select_distance: false, select_bearing: false).joins(:user).pluck(:user_id)
    end

    def self.get_user_distance_from_location(user_id, lat, lon)
      user_location = UserLocation.find_by(user_id: user_id)

      return nil if !user_location || !user_location.geocoded?

      user_location.distance_to([lat, lon], :km)
    end

    def self.search_topics_from_user_location(user_id, distance)
      user_location = UserLocation.find_by(user_id: user_id)

      return [] if !user_location || !user_location.geocoded?

      TopicLocation.near([user_location.latitude, user_location.longitude], distance, units: :km, select_distance: false, select_bearing: false).joins(:topic).pluck(:topic_id)
    end

    def self.search_users_from_topic_location(topic_id, distance)
      topic_location = TopicLocation.find_by(user_id: topic_id)

      return [] if !topic_location || !topic_location.geocoded?

      UserLocation.near([topic_location.latitude, topic_location.longitude], distance, units: :km, select_distance: false, select_bearing: false).joins(:user).pluck(:user_id)
    end
  end
end
