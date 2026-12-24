# frozen_string_literal: true

RSpec.describe Jobs::LocateMemberTowns do
  fab!(:user)

  let(:old_place) do
    {
      "address" => "Example Road, Moab, Utah 84532, United States",
      "city" => "Moab",
      "state" => "Utah",
      "country" => "United States",
      "lat" => "38.51",
      "lon" => "-109.51",
    }
  end

  def result(address, city, state, country, latitude, longitude)
    OpenStruct.new(
      address:,
      city:,
      state:,
      country:,
      latitude:,
      longitude:,
      coordinates: [latitude, longitude],
    )
  end

  let(:moab) do
    result("Moab, Utah, United States", "Moab", "Utah", "United States", 38.57, -109.55)
  end

  def save(place)
    UserCustomField.where(user_id: user.id, name: "geo_location").delete_all
    UserCustomField.create!(user_id: user.id, name: "geo_location", value: place.to_json)
  end

  def row
    Locations::UserLocation.find_by(user_id: user.id)
  end

  it "finds the town of an old place once, and leaves the place as it is" do
    save(old_place)
    Locations::Geocode
      .expects(:perform)
      .with("Moab, Utah, United States", anything)
      .once
      .returns([moab])

    2.times { described_class.new.execute({}) }

    expect(row).to have_attributes(latitude: 38.57, longitude: -109.55, locationtype: "town")
    expect(user.reload.custom_fields["geo_location"]).to eq(old_place.to_json)
  end

  it "goes on when a name can't be stored" do
    save(old_place.merge("countrycode" => "us\u0000"))
    Locations::Geocode.stubs(:perform).returns([moab])

    described_class.new.execute({})

    expect(row).to have_attributes(latitude: 38.57, countrycode: nil)
  end

  it "goes on when one member's place can't be handled" do
    save(old_place)
    Locations::UserLocationProcess.stubs(:locate).raises(ArgumentError)
    Locations::SavedPlaces.expects(:sync).once

    described_class.new.execute({})
  end

  it "looks again after another place is saved" do
    save(old_place)
    Locations::Geocode.stubs(:perform).returns([moab])
    described_class.new.execute({})

    freeze_time 1.minute.from_now
    save(old_place.except("city"))
    Locations::Geocode.stubs(:perform).returns(
      [result("Utah, United States", nil, "Utah", "United States", 39, -111)],
    )
    described_class.new.execute({})

    expect(row).to have_attributes(latitude: 39.0, city: nil)
  end

  it "finds a town whose names were saved in another language" do
    save(old_place.merge("country" => "Vereinigte Staaten"))
    far = result("Moab, Idaho, United States", "Moab", "Idaho", "United States", 46, -114)
    Locations::Geocode.stubs(:perform).returns([far, moab])

    described_class.new.execute({})

    expect(row).to have_attributes(latitude: 38.57, country: "Vereinigte Staaten")
  end

  it "finds the closest of several towns with the same names" do
    save(old_place)
    far = result("Moab, North, Utah, United States", "Moab", "Utah", "United States", 41, -112)
    closer =
      result("Moab, South, Utah, United States", "Moab", "Utah", "United States", 38.2, -109.5)
    Locations::Geocode.stubs(:perform).returns([far, closer, moab])

    described_class.new.execute({})

    expect(row).to have_attributes(latitude: 38.57, longitude: -109.55)
  end

  it "has no point when the only town by that name is somewhere else" do
    save(old_place)
    far = result("Moab, North, Utah, United States", "Moab", "Utah", "United States", 41, -112)
    Locations::Geocode.stubs(:perform).returns([far])

    described_class.new.execute({})

    expect(row).to have_attributes(latitude: 0, locationtype: "unknown")
  end

  it "takes the town and not a park in it, however close that is" do
    save(old_place)
    park =
      result(
        "Moab Park, Moab, Utah, United States",
        "Moab",
        "Utah",
        "United States",
        38.51,
        -109.51,
      )
    Locations::Geocode.stubs(:perform).returns([park, moab])

    described_class.new.execute({})

    expect(row).to have_attributes(latitude: 38.57, longitude: -109.55)
  end

  it "has no point for a town that the map service doesn't know, and asks again a week later" do
    save(old_place)
    Locations::Geocode.expects(:perform).twice.returns([])

    2.times { described_class.new.execute({}) }
    expect(row).to have_attributes(latitude: 0, longitude: 0, locationtype: "unknown")
    expect(Locations::Town.shown(user, Guardian.new(user))).not_to include("lat")

    freeze_time 8.days.from_now
    described_class.new.execute({})
  end

  it "stops when the map service refuses, and goes on the next time" do
    save(old_place)
    5.times do
      UserCustomField.create!(
        user_id: Fabricate(:user).id,
        name: "geo_location",
        value: old_place.to_json,
      )
    end

    Locations::Geocode.expects(:perform).times(3).raises(GeocoderError)
    described_class.new.execute({})
    expect(Locations::UserLocation.count).to eq(0)

    Locations::Geocode.stubs(:perform).returns([moab])
    described_class.new.execute({})
    expect(Locations::UserLocation.where(locationtype: "town").count).to eq(6)
  end

  it "skips cleared places and places without names" do
    Locations::Geocode.expects(:perform).never
    ["", "{}", { "lat" => 1, "lon" => 2, "address" => "Somewhere" }.to_json].each do |value|
      UserCustomField.where(user_id: user.id).delete_all
      UserCustomField.create!(user_id: user.id, name: "geo_location", value: value)
      described_class.new.execute({})
    end
  end
end
