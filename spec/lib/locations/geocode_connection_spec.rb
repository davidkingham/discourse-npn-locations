# frozen_string_literal: true

RSpec.describe Locations::Geocode do
  let(:token) { { "message" => "Not today" }.to_json }

  before do
    SiteSetting.location_geocoding_api_key = "key"
    clear_answers
  end

  after do
    clear_answers
    Geocoder::Configuration.instance.set_defaults
  end

  def answers
    Discourse.redis.without_namespace.scan_each(match: "geocoder:*").to_a
  end

  def clear_answers
    answers.each { |key| Discourse.redis.without_namespace.del(key) }
  end

  def map_service
    stub_request(:get, /api.mapbox.com/)
  end

  def answer(features)
    { status: 200, body: { type: "FeatureCollection", features: features }.to_json }
  end

  def look_up
    described_class.perform("Springfield")
  end

  it "keeps the provider when the map service is down" do
    SiteSetting.stubs(:location_geocoding_provider).returns("mapbox")
    SiteSetting.expects(:location_geocoding_provider=).never
    request = map_service.to_raise(Errno::ECONNREFUSED)

    described_class.set_up

    expect(request).not_to have_been_requested
    expect(Geocoder.config[:lookup]).to eq(:mapbox)
  end

  it "checks a provider that an admin picks" do
    map_service.to_return(status: 403, body: token)
    expect { described_class.set_config(provider: "mapbox") }.to raise_error(GeocoderError)
  end

  describe ".perform" do
    before { described_class.set_config(provider: "mapbox", check: false) }

    it "raises an error for a time-out, a 403, a 500 and a page that isn't JSON" do
      map_service.to_timeout
      expect { look_up }.to raise_error(GeocoderError, I18n.t("location.errors.timeout"))

      map_service.to_return(status: 403, body: token)
      expect { look_up }.to raise_error(GeocoderError, I18n.t("location.errors.request_denied"))

      [500, 502, 503, 504].each do |status|
        map_service.to_return(status: status, body: token)
        expect { look_up }.to raise_error(
          GeocoderError,
          I18n.t("location.errors.service_unavailable"),
        )
      end

      map_service.to_return(status: 200, body: "<html></html>")
      expect { look_up }.to raise_error(GeocoderError)
    end

    it "raises an error when there's no connection" do
      [
        Errno::ECONNREFUSED,
        Errno::ECONNRESET,
        Errno::EPIPE,
        Errno::EHOSTUNREACH,
        SocketError,
        Socket::ResolutionError,
        OpenSSL::SSL::SSLError,
        EOFError,
      ].each do |error|
        map_service.to_raise(error)
        expect { look_up }.to raise_error(GeocoderError, I18n.t("location.errors.socket")),
        error.name
      end
    end

    it "asks again after a day" do
      request = map_service.to_return(answer([]))
      2.times { expect(look_up).to eq([]) }

      expect(request).to have_been_requested.once
      expect(answers.map { |key| Discourse.redis.without_namespace.ttl(key) }).to contain_exactly(
        be_between(1.day - 1.minute, 1.day),
      )
    end

    it "asks again when an answer was broken" do
      map_service.to_return(status: 200, body: "<html></html>").then.to_return(answer([]))
      expect { look_up }.to raise_error(GeocoderError)
      expect(look_up).to eq([])
    end
  end
end
