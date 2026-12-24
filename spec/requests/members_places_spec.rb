# frozen_string_literal: true

# What everyone may see of a member's place, whatever is stored.
RSpec.describe "Members' places" do
  fab!(:owner) { Fabricate(:user, username: "Owner_1", trust_level: 2, refresh_auto_groups: true) }
  fab!(:other) { Fabricate(:user, refresh_auto_groups: true) }
  fab!(:admin)
  fab!(:group) { Fabricate(:group, visibility_level: 0, members_visibility_level: 0) }
  fab!(:topic) { Fabricate(:topic, user: owner) }
  fab!(:post) { Fabricate(:post, topic: topic, user: owner) }

  let(:place) do
    {
      "address" => "Example Park, 1 Example Road, Moab, Utah 84532, United States",
      "street" => "1 Example Road",
      "city" => "Moab",
      "state" => "Utah",
      "postalcode" => "84532",
      "country" => "United States",
      "countrycode" => "us",
      "lat" => 38.512345,
      "lon" => -109.512345,
    }
  end
  let(:names) do
    {
      "address" => "Moab, Utah, United States",
      "city" => "Moab",
      "state" => "Utah",
      "country" => "United States",
      "countrycode" => "us",
    }
  end
  let(:town) { names.merge("lat" => 38.57, "lon" => -109.55) }

  let(:paths) do
    [
      "/u/Owner_1.json",
      "/u/Owner_1/card.json",
      "/user-cards.json?user_ids=#{owner.id}",
      "/t/#{topic.id}.json",
      "/t/#{topic.id}/posts.json?post_ids[]=#{post.id}",
      "/posts/#{post.id}.json",
      "/directory_items.json?period=location",
      "/directory_items.json?period=daily",
      "/groups/#{group.name}/members.json?include_custom_fields=true&order=custom_field&order_field=geo_location",
      "/t/#{topic.slug}/#{topic.id}",
      "/u/Owner_1",
    ]
  end

  before do
    SiteSetting.location_users_map = true
    SiteSetting.enable_user_directory = true
    group.add(owner)
    DirectoryItem.refresh!
    UserCustomField.create!(user_id: owner.id, name: "geo_location", value: place.to_json)
    # As in the versions before, which kept the exact point here too.
    Locations::UserLocation.insert!(
      { user_id: owner.id, latitude: 38.512345, longitude: -109.512345, city: "Moab" },
    )
  end

  def locate
    result =
      OpenStruct.new(
        address: "Moab, Utah, United States",
        city: "Moab",
        state: "Utah",
        country: "United States",
        latitude: 38.57,
        longitude: -109.55,
        coordinates: [38.57, -109.55],
      )
    Locations::Geocode.stubs(:perform).returns([result])
    Jobs::LocateMemberTowns.new.execute({})
  end

  def place_on_map
    get "/directory_items.json?period=location"
    response.parsed_body["directory_items"].map { |item| JSON.parse(item["user"]["geo_location"]) }
  end

  def expect_no_more_than_the_town
    paths.each do |path|
      get path
      expect(response.body).not_to include("Example"), path
      expect(response.body).not_to include("84532"), path
      expect(response.body).not_to include("12345"), path
      yield path if block_given?
    end
  end

  shared_examples "someone who is signed in" do
    before { sign_in(viewer) }

    it "sees the town and its point" do
      locate
      expect_no_more_than_the_town { |path| expect(response.status).to eq(200), path }

      expect(place_on_map).to eq([town])

      get "/u/Owner_1.json"
      expect(response.parsed_body["user"]["geo_location"]).to eq(town)

      get "/user-cards.json?user_ids=#{owner.id}"
      expect(response.parsed_body["users"][0]["geo_location"]).to eq(town)

      get "/t/#{topic.id}.json"
      post = response.parsed_body["post_stream"]["posts"][0]
      expect(post["user_custom_fields"]["geo_location"]).to eq(names)
    end

    it "gets places in no other list of members than the map's" do
      locate
      [
        "/directory_items.json?period=daily",
        "/groups/#{group.name}/members.json?include_custom_fields=true&order=custom_field&order_field=geo_location",
      ].each do |path|
        get path
        expect(response.body).to include("Owner_1"), path
        expect(response.body).not_to include("Moab"), path
      end
    end

    it "doesn't see the point of the town before for a town that was just picked" do
      locate
      picked = names.merge("address" => "Springfield, Utah, United States", "city" => "Springfield")
      UserCustomField.where(user_id: owner.id, name: "geo_location").update_all(
        value: picked.to_json,
      )

      get "/u/Owner_1.json"
      expect(response.parsed_body["user"]["geo_location"]).to eq(picked)
    end

    it "sees only the names while the point of the town isn't known" do
      expect_no_more_than_the_town

      get "/u/Owner_1.json"
      expect(response.parsed_body["user"]["geo_location"]).to eq(names)
      expect(place_on_map).to eq([])
    end
  end

  context "with another member" do
    let(:viewer) { other }

    include_examples "someone who is signed in"
  end

  context "with the member" do
    let(:viewer) { owner }

    include_examples "someone who is signed in"

    it "has the town on the current user" do
      sign_in(owner)
      get "/session/current.json"
      expect(response.parsed_body["current_user"]["geo_location"]).to eq(names)
      expect(response.body).not_to include("Example")
    end
  end

  context "with an admin" do
    let(:viewer) { admin }

    include_examples "someone who is signed in"
  end

  context "with a guest" do
    before { locate }

    it "shows nothing" do
      expect_no_more_than_the_town do |path|
        expect(response.body).not_to include("Moab"), path
        expect(response.body).not_to include("Utah"), path
        expect(response.body).not_to include("38.57"), path
      end

      get "/directory_items.json?period=location"
      expect(response.status).to eq(403)
    end

    it "shows the town when an admin turns that on" do
      SiteSetting.location_users_visible_to_guests = true

      expect_no_more_than_the_town { |path| expect(response.status).to eq(200), path }
      expect(place_on_map).to eq([town])
      get "/t/#{topic.id}.json"
      post = response.parsed_body["post_stream"]["posts"][0]
      expect(post["user_custom_fields"]["geo_location"]).to eq(names)
    end
  end

  it "stays off the public fields, also when an admin adds it there" do
    SiteSetting.public_user_custom_fields = "geo_location|another_field"
    UserCustomField.create!(user_id: owner.id, name: "another_field", value: "hello")
    locate
    expect_no_more_than_the_town { |path| expect(response.body).not_to include("Moab"), path }
    get "/t/#{topic.id}.json"
    expect(response.parsed_body["post_stream"]["posts"][0]["user_custom_fields"]).to eq(
      "another_field" => "hello",
    )

    sign_in(admin)
    expect_no_more_than_the_town
  end

  it "forgets the place of a member who is made anonymous" do
    locate
    Jobs.run_immediately!
    UserAnonymizer.new(owner, admin).make_anonymous
    Jobs::LocateMemberTowns.new.execute({})

    expect(UserCustomField.where(user_id: owner.id, name: "geo_location")).to be_empty
    expect(Locations::UserLocation.where(user_id: owner.id)).to be_empty
  end

  it "shows nothing in a list that was loaded without the places" do
    User.preload_custom_fields([owner], ["another_field"])
    expect(Locations::Town.shown(owner, Guardian.new(admin))).to be_nil
  end

  it "leaves the places of topics alone" do
    topic.custom_fields["location"] = { "geo_location" => place }
    topic.save_custom_fields

    get "/t/#{topic.id}.json"
    expect(response.parsed_body["location"]["geo_location"]).to eq(place)
  end
end
