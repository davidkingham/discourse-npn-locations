# frozen_string_literal: true

RSpec.describe Locations::UserExtension do
  fab!(:user)

  let(:park) do
    {
      "address" => "Example Park, Moab, Utah 84532, United States",
      "city" => "Moab",
      "state" => "Utah",
      "postalcode" => "84532",
      "country" => "United States",
      "countrycode" => "us",
      "lat" => 38.51,
      "lon" => -109.51,
      "level" => "town",
    }
  end
  let(:town) do
    {
      "address" => "Moab, Utah, United States",
      "city" => "Moab",
      "state" => "Utah",
      "country" => "United States",
      "countrycode" => "us",
    }
  end

  def stored
    UserCustomField.where(user_id: user.id, name: "geo_location").pick(:value)
  end

  it "keeps the town when a place is saved with the other custom fields" do
    expect_enqueued_with(job: :locate_member_town, args: { user_id: user.id }) do
      user.custom_fields["geo_location"] = park.to_json
      user.save_custom_fields
    end

    expect(JSON.parse(stored)).to eq(town)
    expect(JSON.parse(user.custom_fields["geo_location"])).to eq(town)
  end

  it "keeps the town when a place is upserted" do
    expect_enqueued_with(job: :locate_member_town, args: { user_id: user.id }) do
      user.upsert_custom_fields(geo_location: park)
    end

    expect(JSON.parse(stored)).to eq(town)
  end

  it "keeps the town when a single field is created" do
    user.create_singular("geo_location", park)
    expect(JSON.parse(stored)).to eq(town)

    user.create_singular("another_field", "hello")
    expect(user.reload.custom_fields["another_field"]).to eq("hello")
  end

  it "keeps the state or the country of a place outside a town" do
    user.upsert_custom_fields("geo_location" => park.except("city").to_json)
    expect(JSON.parse(stored)["address"]).to eq("Utah, United States")

    user.upsert_custom_fields("geo_location" => park.slice("country", "lat", "lon").to_json)
    expect(JSON.parse(stored)).to eq("address" => "United States", "country" => "United States")
  end

  it "keeps nothing of a place without names" do
    user.upsert_custom_fields("geo_location" => park.slice("address", "lat", "lon").to_json)
    expect(stored).to eq("")
  end

  it "leaves the place alone when something else is saved" do
    UserCustomField.create!(user_id: user.id, name: "geo_location", value: park.to_json)

    expect_not_enqueued_with(job: :locate_member_town) do
      user.custom_fields["dismissed_region_suggestion"] = true
      user.save_custom_fields
      user.upsert_custom_fields("dismissed_location_prompt" => true)
    end

    expect(JSON.parse(stored)).to eq(park)
  end

  it "clears a place" do
    user.upsert_custom_fields("geo_location" => park.to_json)
    user.custom_fields["geo_location"] = ""
    user.save_custom_fields
    expect(stored).to eq("")

    user.custom_fields.delete("geo_location")
    user.save_custom_fields
    expect(stored).to eq(nil)
  end
end
