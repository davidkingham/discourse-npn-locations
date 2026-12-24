# frozen_string_literal: true

require "geocoder/results/mapbox"

RSpec.describe Jobs::LocateMemberTown do
  fab!(:user)

  let(:town) do
    {
      "address" => "Moab, Utah, United States",
      "city" => "Moab",
      "state" => "Utah",
      "country" => "United States",
      "countrycode" => "us",
    }
  end

  # An answer in the shape that Mapbox gives.
  def result(id, text, place_name, lon, lat, *context)
    Geocoder::Result::Mapbox.new(
      {
        "id" => id,
        "text" => text,
        "place_name" => place_name,
        "geometry" => {
          "coordinates" => [lon, lat],
        },
        "context" => context.map { |part, name| { "id" => part, "text" => name } },
      },
    )
  end

  let(:in_utah) { [%w[region.1 Utah], ["country.1", "United States"]] }
  let(:street) do
    result(
      "address.1",
      "Example Road",
      "Example Road, Moab, Utah 84532, United States",
      -109.5,
      38.5,
      %w[place.1 Moab],
      *in_utah,
    )
  end
  let(:moab) { result("place.1", "Moab", "Moab, Utah, United States", -109.55, 38.57, *in_utah) }
  let(:utah) do
    result("region.1", "Utah", "Utah, United States", -111, 39, ["country.1", "United States"])
  end

  def save(place)
    user.upsert_custom_fields("geo_location" => place.to_json)
  end

  def stored
    JSON.parse(UserCustomField.where(user_id: user.id, name: "geo_location").pick(:value))
  end

  it "adds the point of the town, and puts the member on the map" do
    Locations::Geocode.expects(:perform).with(town["address"], anything).returns([street, moab])
    save(town)

    described_class.new.execute(user_id: user.id)

    expect(stored).to eq(town.merge("lat" => 38.57, "lon" => -109.55, "level" => "town"))
    expect(Locations::UserLocation.find_by(user_id: user.id)).to have_attributes(
      latitude: 38.57,
      longitude: -109.55,
      city: "Moab",
      state: "Utah",
      street: nil,
      postalcode: nil,
    )
  end

  it "adds the point of a state" do
    Locations::Geocode.stubs(:perform).returns([moab, utah])
    save(town.except("city"))

    described_class.new.execute(user_id: user.id)

    expect(stored).to include("address" => "Utah, United States", "lat" => 39.0, "lon" => -111.0)
  end

  it "runs again later when the map service doesn't answer" do
    save(town)

    Locations::Geocode.stubs(:perform).raises(GeocoderError)

    expect { described_class.new.execute(user_id: user.id) }.to raise_error(GeocoderError)
    expect(stored).to eq(town)
  end

  it "keeps the names of a town that the map service doesn't know" do
    save(town)
    Locations::Geocode.stubs(:perform).returns([utah])

    described_class.new.execute(user_id: user.id)

    expect(stored).to eq(town)
    expect(Locations::UserLocation.find_by(user_id: user.id).to_town).to eq(nil)
  end

  it "leaves a place that was saved or cleared meanwhile" do
    save(town)
    Locations::Geocode
      .stubs(:perform)
      .with do
        save(town.except("city"))
        true
      end
      .returns([moab])

    described_class.new.execute(user_id: user.id)
    expect(stored["address"]).to eq("Utah, United States")

    user.upsert_custom_fields("geo_location" => "")
    Locations::Geocode.expects(:perform).never
    described_class.new.execute(user_id: user.id)
  end
end
