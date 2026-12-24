# frozen_string_literal: true

module ::Locations
  # What SavedPlaces changed, so that it can be put back. Never sent anywhere.
  class PlaceCopy < ActiveRecord::Base
    self.table_name = "locations_place_copies"
  end
end

# == Schema Information
#
# Table name: locations_place_copies
#
#  id           :bigint           not null, primary key
#  map_row      :jsonb
#  place_after  :text
#  place_before :text
#  created_at   :datetime         not null
#  place_id     :bigint
#  user_id      :integer          not null
#
# Indexes
#
#  index_locations_place_copies_on_place_id  (place_id) UNIQUE
#  index_locations_place_copies_on_user_id   (user_id)
#
