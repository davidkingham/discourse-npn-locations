# frozen_string_literal: true

RSpec.describe Locations::SavedPlaces do
  fab!(:user)

  let(:names) do
    {
      "address" => "Moab, Utah, United States",
      "city" => "Moab",
      "state" => "Utah",
      "country" => "United States",
    }
  end
  let(:without_point) { names.merge("level" => "unknown") }
  let(:town) { names.merge("lat" => 38.57, "lon" => -109.55, "level" => "town") }
  let(:exact) do
    names.merge(
      "address" => "Example Road, Moab",
      "postalcode" => "1",
      "lat" => 38.51,
      "lon" => -109.5,
    )
  end

  def save(place)
    UserCustomField.where(user_id: user.id, name: "geo_location").delete_all
    value = place.is_a?(String) ? place : place.to_json
    UserCustomField.create!(user_id: user.id, name: "geo_location", value: value)
  end

  def stored
    UserCustomField.where(user_id: user.id, name: "geo_location").pick(:value)
  end

  def change_in_place(value)
    UserCustomField.where(user_id: user.id, name: "geo_location").update_all(value: value)
  end

  def map_row(**attributes)
    Locations::UserLocation.upsert(
      {
        user_id: user.id,
        latitude: 38.57,
        longitude: -109.55,
        city: "Moab",
        state: "Utah",
        country: "United States",
        locationtype: "town",
        updated_at: 1.minute.from_now,
        **attributes,
      },
      unique_by: :user_id,
    )
  end

  def sync(on:)
    SiteSetting.location_shorten_saved_places = on
    described_class.sync
  end

  it "changes nothing unless an admin turns it on" do
    save(exact)
    map_row
    described_class.sync

    expect(stored).to eq(exact.to_json)
    expect(Locations::PlaceCopy.count).to eq(0)
  end

  it "brings a place down to its town, and puts it back" do
    save(exact)
    map_row

    2.times { sync(on: true) }
    expect(JSON.parse(stored)).to eq(town)

    2.times { sync(on: false) }
    expect(stored).to eq(exact.to_json)
    expect(Locations::PlaceCopy.count).to eq(0)
  end

  it "keeps the names when the map service doesn't know the town" do
    save(exact)
    map_row(latitude: 0, longitude: 0, locationtype: "unknown")
    sync(on: true)

    expect(JSON.parse(stored)).to eq(without_point)
  end

  it "doesn't look for that town again, and still puts the place back" do
    save(exact)
    map_row(latitude: 0, longitude: 0, locationtype: "unknown")
    sync(on: true)

    Locations::Geocode.expects(:perform).never
    freeze_time 8.days.from_now
    Jobs::LocateMemberTowns.new.execute({})
    Jobs::LocateMemberTown.new.execute(user_id: user.id)
    expect(JSON.parse(stored)).to eq(without_point)

    sync(on: false)
    expect(stored).to eq(exact.to_json)
  end

  it "leaves the place alone while the map service has errors" do
    save(exact)
    SiteSetting.location_shorten_saved_places = true
    Locations::Geocode.stubs(:perform).raises(GeocoderError)
    Jobs::LocateMemberTowns.new.execute({})

    expect(stored).to eq(exact.to_json)
  end

  it "waits until the town of the saved place has been looked up" do
    save(exact)
    sync(on: true)
    expect(stored).to eq(exact.to_json)

    map_row(updated_at: 1.day.ago)
    sync(on: true)
    expect(stored).to eq(exact.to_json)

    map_row
    sync(on: true)
    expect(JSON.parse(stored)).to eq(town)
  end

  it "never takes the point of another town" do
    save(exact)
    map_row(city: "Elsewhere")
    sync(on: true)

    expect(JSON.parse(stored)).to eq(without_point)
  end

  it "leaves towns and places without a name alone" do
    map_row
    [town, names, { "lat" => 1, "lon" => 2 }].each do |place|
      save(place)
      sync(on: true)
      expect(stored).to eq(place.to_json)
    end
    expect(Locations::PlaceCopy.count).to eq(0)
  end

  it "doesn't overwrite a place that the member saves in that moment" do
    save(exact)
    map_row
    row = Locations::UserLocation.find_by(user_id: user.id)
    Locations::UserLocation
      .stubs(:find_by)
      .with do
        change_in_place(names.merge("city" => "Springfield").to_json)
        true
      end
      .returns(row)
    sync(on: true)

    expect(JSON.parse(stored)["city"]).to eq("Springfield")
    expect(Locations::PlaceCopy.count).to eq(0)
  end

  it "changes no place without its copy, and goes on with the others" do
    save(exact)
    map_row
    user_2 = Fabricate(:user)
    UserCustomField.create!(user_id: user_2.id, name: "geo_location", value: exact.to_json)
    map_row(user_id: user_2.id)

    create = Locations::PlaceCopy.method(:create!)
    Locations::PlaceCopy
      .stubs(:create!)
      .with { |copy| copy[:user_id] == user.id }
      .raises(ActiveRecord::StatementInvalid, "Example Road")
    Locations::PlaceCopy
      .stubs(:create!)
      .with { |copy| copy[:user_id] == user_2.id && create.call(**copy) }
    Rails.logger.expects(:warn).with { |message| message.exclude?("Example") }
    sync(on: true)

    expect(stored).to eq(exact.to_json)
    second = UserCustomField.where(user_id: user_2.id, name: "geo_location").pick(:value)
    expect(JSON.parse(second)).to eq(town)
  end

  it "shortens both places of a member who has two, and puts both back" do
    save(exact)
    other = exact.merge("city" => "Springfield", "lon" => -100).to_json
    UserCustomField.create!(user_id: user.id, name: "geo_location", value: other)
    map_row
    values = -> { UserCustomField.where(name: "geo_location").order(:id).pluck(:value) }

    2.times { sync(on: true) }
    expect(values.call.join).not_to include("Example Road")

    sync(on: false)
    expect(values.call).to eq([exact.to_json, other])
  end

  it "puts nothing back over a place that was changed since" do
    save(exact)
    map_row
    sync(on: true)

    change_in_place(names.to_json)
    sync(on: false)

    expect(stored).to eq(names.to_json)
  end

  it "forgets the old place when the member clears theirs and picks the same town again" do
    save(exact)
    map_row
    sync(on: true)
    shortened = stored

    user.reload.upsert_custom_fields("geo_location" => "")
    change_in_place(shortened)
    sync(on: false)

    expect(stored).to eq(shortened)
  end

  it "forgets the old place when a script changes it" do
    save(exact)
    map_row
    sync(on: true)

    change_in_place("")
    sync(on: true)

    expect(Locations::PlaceCopy.where.not(place_before: nil)).to be_empty
  end

  it "keeps the copy when the member saves something else" do
    save(exact)
    map_row
    sync(on: true)

    user.reload.custom_fields["another_field"] = "hello"
    user.save_custom_fields
    sync(on: false)

    expect(stored).to eq(exact.to_json)
  end

  it "brings nothing back for a member who was made anonymous" do
    Jobs.run_immediately!
    cleared = Fabricate(:user)
    map_row(user_id: cleared.id, street: "Example Road", locationtype: nil)
    save(exact)
    map_row
    sync(on: true)

    [user, cleared].each { |u| UserAnonymizer.new(u, Fabricate(:admin)).make_anonymous }
    expect(Locations::PlaceCopy.count).to eq(0)

    sync(on: false)
    expect(stored).to be_nil
    expect(Locations::UserLocation.count).to eq(0)
  end

  it "takes members who cleared their place off the map, and puts them back" do
    save("")
    map_row(street: "Example Road", locationtype: nil)

    sync(on: true)
    expect(Locations::UserLocation.where(user_id: user.id)).to be_empty

    sync(on: false)
    expect(Locations::UserLocation.find_by(user_id: user.id)).to have_attributes(
      street: "Example Road",
      latitude: 38.57,
    )
  end

  it "keeps the copies for 30 days, and not for people who are gone" do
    save(exact)
    map_row
    sync(on: true)

    freeze_time 29.days.from_now
    sync(on: true)
    expect(Locations::PlaceCopy.count).to eq(1)

    freeze_time 2.days.from_now
    SiteSetting.location_enabled = false
    Jobs::LocateMemberTowns.new.execute({})
    expect(Locations::PlaceCopy.count).to eq(0)
    expect(JSON.parse(stored)).to eq(town)
  end

  it "puts the place back when the setting is turned off just in time" do
    save(exact)
    map_row
    sync(on: true)

    freeze_time (30.days - 1.minute).from_now
    SiteSetting.location_shorten_saved_places = false
    freeze_time 5.minutes.from_now
    described_class.sync

    expect(stored).to eq(exact.to_json)
  end

  it "forgets the copy when the account is deleted" do
    save(exact)
    map_row
    sync(on: true)
    UserDestroyer.new(Discourse.system_user).destroy(user)

    expect(Locations::PlaceCopy.count).to eq(0)
  end

  it "runs after the towns have been looked up" do
    save(exact)
    SiteSetting.location_shorten_saved_places = true
    answer =
      OpenStruct.new(
        address: "Moab, Utah, United States",
        city: "Moab",
        state: "Utah",
        country: "United States",
        latitude: 38.57,
        longitude: -109.55,
        coordinates: [38.57, -109.55],
      )
    Locations::Geocode.stubs(:perform).returns([answer])
    Jobs::LocateMemberTowns.new.execute({})

    expect(JSON.parse(stored)).to eq(town)
  end
end
