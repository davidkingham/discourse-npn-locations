# frozen_string_literal: true
require "rails_helper"

RSpec.describe UsersController do
  fab!(:user)
  let!(:user_field) { Fabricate(:user_field, editable: true) }

  before do
    sign_in(user)
    SiteSetting.location_enabled = true
    SiteSetting.location_users_map = true
  end

  def parsed_geo_location_for(user)
    user.reload
    raw = user.custom_fields["geo_location"]
    return nil if raw.blank? || raw == "{}"

    raw.is_a?(String) ? JSON.parse(raw) : raw
  end

  context "locations plugin checks for valid geolocation parameters which at minimum need to include both latitude and longitude" do
    it "keeps the town, state and country of a place" do
      put "/u/#{user.username}.json",
          params: {
            custom_fields: {
              geo_location: {
                address: "Example Park, Moab, Utah 84532, United States",
                city: "Moab",
                state: "Utah",
                postalcode: "84532",
                country: "United States",
                countrycode: "us",
                lat: 10,
                lon: 12,
              }.to_json,
            },
          }

      expect(response.status).to eq(200)
      town = {
        "address" => "Moab, Utah, United States",
        "city" => "Moab",
        "state" => "Utah",
        "country" => "United States",
        "countrycode" => "us",
      }
      expect(response.parsed_body["user"]["geo_location"]).to eq(town)
      expect(parsed_geo_location_for(user)).to eq(town)
    end

    it "accepts a place that isn't sent as a string" do
      put "/u/#{user.username}.json",
          params: {
            custom_fields: {
              geo_location: {
                city: "Moab",
                country: "United States",
                lat: 10,
              },
            },
          }

      expect(response.status).to eq(200)
      expect(parsed_geo_location_for(user)).to eq(
        "address" => "Moab, United States",
        "city" => "Moab",
        "country" => "United States",
      )
    end

    it "keeps the point of a town that is sent again" do
      town = {
        address: "Moab, Utah, United States",
        city: "Moab",
        state: "Utah",
        country: "United States",
        lat: 38.57,
        lon: -109.55,
        level: "town",
      }
      UserCustomField.create!(user_id: user.id, name: "geo_location", value: town.to_json)

      expect_not_enqueued_with(job: :locate_member_town) do
        put "/u/#{user.username}.json",
            params: {
              custom_fields: {
                geo_location: town.merge(lat: 1, lon: 2).to_json,
              },
            }
      end

      expect(response.status).to eq(200)
      expect(parsed_geo_location_for(user)).to eq(town.stringify_keys)
    end

    it "doesn't allow user to upload invalid geolocation to their profile" do
      put "/u/#{user.username}.json",
          params: {
            custom_fields: {
              geo_location: { lat: 10, lon: 12 }.to_json,
            },
          }

      expect(response.status).to eq(400)
      result = response.parsed_body
      expect(result["error_type"]).to eq("invalid_parameters")
    end

    it "keeps the town of an old place that is sent along unchanged" do
      place = { address: "1 Example Road, Moab", city: "Moab", lat: 38.5, lon: -109.5 }.to_json
      UserCustomField.create!(user_id: user.id, name: "geo_location", value: place)

      put "/u/#{user.username}.json", params: { custom_fields: { geo_location: place } }

      expect(response.status).to eq(200)
      expect(parsed_geo_location_for(user)).to eq("address" => "Moab", "city" => "Moab")
    end

    it "lets a member save other preferences with an old place that has no names" do
      place = { address: "Somewhere", lat: 1, lon: 2 }.to_json
      UserCustomField.create!(user_id: user.id, name: "geo_location", value: place)

      put "/u/#{user.username}.json",
          params: {
            name: "New Name",
            custom_fields: {
              geo_location: place,
            },
          }

      expect(response.status).to eq(200)
      expect(user.reload.name).to eq("New Name")
      expect(parsed_geo_location_for(user)).to eq(JSON.parse(place))
    end

    it "allows user to upload a different custom user field who doesn't have a location" do
      put "/u/#{user.username}.json",
          params: {
            user_fields: {
              user_field.id.to_s => "happy",
            },
          }

      expect(response.status).to eq(200)
      result = response.parsed_body
      expect(result["success"]).to eq("OK")

      user.reload
      expect(user.user_fields[user_field.id.to_s]).to eq("happy")
    end

    it "allows user to clear their geolocation (no location)" do
      # seed a location first
      UserCustomField.create!(
        user_id: user.id,
        name: "geo_location",
        value: { lat: 1, lon: 2, address: "Somewhere" }.to_json,
      )
      Locations::UserLocation.insert!({ user_id: user.id, latitude: 1, longitude: 2 })

      put "/u/#{user.username}.json",
          params: {
            custom_fields: {
              geo_location: "",
            },
          }

      expect(response.status).to eq(200)
      result = response.parsed_body
      expect(result["success"]).to eq("OK")

      user.reload
      # cleared means blank string or missing key depending on upstream behavior
      expect(user.custom_fields["geo_location"]).to be_blank
      expect(Locations::UserLocation.exists?(user_id: user.id)).to eq(false)
    end
  end
end
