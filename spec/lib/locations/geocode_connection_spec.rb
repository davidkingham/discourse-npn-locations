# frozen_string_literal: true

RSpec.describe Locations::Geocode do
  after { Geocoder::Configuration.instance.set_defaults }

  it "says so when the map service can't be reached, instead of finding nothing" do
    stub_request(:get, /nominatim/).to_raise(Errno::ECONNREFUSED)

    expect { described_class.set_config(provider: "nominatim") }.to raise_error(GeocoderError)
    expect { described_class.perform("Moab") }.to raise_error(GeocoderError)
  end
end
