# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Topic map" do
  fab!(:admin)
  fab!(:announcements_category) do
    Fabricate(
      :category_with_definition,
      user: admin,
      name: "Announcements",
      slug: "announcements",
      custom_fields: {
        location_enabled: true,
      },
    )
  end
  fab!(:software_category) do
    Fabricate(
      :category_with_definition,
      user: admin,
      name: "Software",
      slug: "software",
      custom_fields: {
        location_enabled: true,
      },
    )
  end
  fab!(:regions_category) do
    Fabricate(
      :category_with_definition,
      user: admin,
      name: "Regions",
      slug: "regions",
      custom_fields: {
        location_enabled: true,
      },
    )
  end
  fab!(:europe_category) do
    Fabricate(
      :category_with_definition,
      user: admin,
      name: "Europe",
      slug: "europe",
      parent_category_id: regions_category.id,
      custom_fields: {
        location_enabled: true,
      },
    )
  end

  let(:topic_map_page) { PageObjects::Pages::TopicMap.new }

  def create_topic_with_location(title:, category:, lat:, lon:, **address)
    topic = Fabricate(:topic, user: admin, category: category, title: title)

    topic.custom_fields["location"] = {
      "geo_location" => { "lat" => lat.to_s, "lon" => lon.to_s, **address.stringify_keys },
    }
    topic.custom_fields["has_geo_location"] = true
    topic.save_custom_fields(true)

    Locations::TopicLocation.create!(topic: topic, latitude: lat, longitude: lon)
    topic
  end

  before do
    SiteSetting.location_enabled = true
    SiteSetting.location_category_map_filter = true
    SiteSetting.location_map_maker_cluster_enabled = false
    SiteSetting.location_hide_labels = false
    SiteSetting.location_sidebar_menu_map_link = true
    allow_any_instance_of(Locations::TopicLocation).to receive(:geocode)
    allow_any_instance_of(Locations::TopicLocation).to receive(:reverse_geocode)

    announcements_category.set_permissions(everyone: :full)
    announcements_category.save!
    software_category.set_permissions(everyone: :full)
    software_category.save!
    regions_category.set_permissions(everyone: :full)
    regions_category.save!
    europe_category.set_permissions(everyone: :full)
    europe_category.save!

    create_topic_with_location(
      title: "Coolest thing you have seen today",
      category: announcements_category,
      lat: 23.13608785,
      lon: -82.34999917,
    )
    create_topic_with_location(
      title: "The Room Appreciation Topic",
      category: software_category,
      lat: 12.9716,
      lon: 77.5946,
    )
    create_topic_with_location(
      title: "Regions parent marker",
      category: regions_category,
      lat: 40.7128,
      lon: -74.0060,
    )
    create_topic_with_location(
      title: "Regions child marker",
      category: europe_category,
      lat: 48.8566,
      lon: 2.3522,
      address: "Paris, France",
      city: "Paris",
    )

    sign_in(admin)
  end

  it "shows markers for the selected category only" do
    announcements_category.update!(default_view: "map")
    topic_map_page.visit_category(announcements_category)

    expect(topic_map_page.has_map?).to eq(true)
    expect(topic_map_page.has_marker_count?(1)).to eq(true)
    expect(topic_map_page.has_topic_tooltip?("Coolest thing you have seen today")).to eq(true)
    expect(topic_map_page.has_no_topic_tooltip?("The Room Appreciation Topic")).to eq(true)
  end

  it "shows the map when visiting a category map filter directly" do
    topic_map_page.visit_category(announcements_category, filter: "map")

    expect(topic_map_page.has_map?).to eq(true)
    expect(topic_map_page.has_marker_count?(1)).to eq(true)
    expect(topic_map_page.has_topic_tooltip?("Coolest thing you have seen today")).to eq(true)
  end

  it "shows parent and subcategory markers on the category all route when map is the default view" do
    regions_category.update!(default_view: "map")
    topic_map_page.visit_category(regions_category, scope: "all")

    expect(topic_map_page.has_map?).to eq(true)
    expect(topic_map_page.has_marker_count?(2)).to eq(true)
    expect(topic_map_page.has_topic_tooltip?("Regions parent marker")).to eq(true)
    expect(topic_map_page.has_topic_tooltip?("Regions child marker")).to eq(true)
  end

  it "excludes subcategory markers on the category none map filter" do
    topic_map_page.visit_category(regions_category, scope: "none", filter: "map")

    expect(topic_map_page.has_map?).to eq(true)
    expect(topic_map_page.has_marker_count?(1)).to eq(true)
    expect(topic_map_page.has_topic_tooltip?("Regions parent marker")).to eq(true)
    expect(topic_map_page.has_no_topic_tooltip?("Regions child marker")).to eq(true)
  end

  it "shows markers from multiple categories on the global map" do
    topic_map_page.visit_general

    expect(topic_map_page.has_map?).to eq(true)
    expect(topic_map_page.has_marker_count?(4)).to eq(true)
    expect(topic_map_page.has_topic_tooltip?("Coolest thing you have seen today")).to eq(true)
    expect(topic_map_page.has_topic_tooltip?("The Room Appreciation Topic")).to eq(true)
  end

  it "searches the geocoded address, and searches again when the choice changes" do
    topic_map_page.visit_general
    expect(topic_map_page.has_marker_count?(4)).to eq(true)

    topic_map_page.search("paris")
    expect(topic_map_page.has_marker_count?(0)).to eq(true)

    topic_map_page.choose_search_type("Address")
    expect(topic_map_page.has_marker_count?(1)).to eq(true)
    expect(topic_map_page.has_topic_tooltip?("Regions child marker")).to eq(true)

    topic_map_page.choose_search_type("City")
    expect(topic_map_page.has_marker_count?(1)).to eq(true)
  end

  it "fits the screen on a phone", mobile: true do
    topic_map_page.visit_general

    expect(topic_map_page.has_map?).to eq(true)
    expect(topic_map_page.has_search_inside_map?).to eq(true)

    topic_map_page.expand
    expect(topic_map_page.has_map_below_header?).to eq(true)
    expect(topic_map_page.has_search_inside_map?).to eq(true)
  end

  it "clears every marker when searching after leaving full screen" do
    topic_map_page.visit_general
    topic_map_page.expand
    expect(topic_map_page.has_map_below_header?).to eq(true)

    topic_map_page.compress
    expect(topic_map_page.has_marker_count?(4)).to eq(true)

    topic_map_page.search("nowhere")
    expect(topic_map_page.has_marker_count?(0)).to eq(true)
  end

  it "says when a search finds nothing" do
    topic_map_page.visit_general
    expect(topic_map_page.has_marker_count?(4)).to eq(true)
    expect(topic_map_page.has_no_empty_search_message?).to eq(true)

    topic_map_page.search("nowhere")
    expect(topic_map_page.has_empty_search_message?).to eq(true)

    topic_map_page.search("")
    expect(topic_map_page.has_marker_count?(4)).to eq(true)
    expect(topic_map_page.has_no_empty_search_message?).to eq(true)
  end

  shared_examples "a map that opens and closes" do
    it "goes in and out of full screen, and closes on a press outside" do
      open_map
      topic_map_page.expand
      expect(topic_map_page.has_map_below_header?).to eq(true)
      expect(topic_map_page.has_uncovered_header?).to eq(true)

      topic_map_page.compress
      expect(topic_map_page.has_small_map?).to eq(true)

      find(outside).click
      expect(topic_map_page.has_no_map?).to eq(true)
    end
  end

  context "with the map on a topic" do
    let(:topic) do
      create_topic_with_location(
        title: "A quiet morning by the lagoon",
        category: software_category,
        lat: 12.9716,
        lon: 77.5946,
      )
    end
    let(:outside) { ".d-header .contents" }

    before { Fabricate(:post, topic: topic) }

    def open_map
      page.visit(topic.relative_url)
      find(".location-topic-map button").click
      expect(topic_map_page.has_small_map?).to eq(true)
    end

    it "opens below its button, and the button closes it" do
      open_map
      expect(topic_map_page.has_map_below_button?).to eq(true)
      expect(topic_map_page.has_uncovered_header?).to eq(true)

      find(".location-topic-map button").click
      expect(topic_map_page.has_no_map?).to eq(true)
    end

    include_examples "a map that opens and closes"

    context "when on a phone", mobile: true do
      it "opens below its button, inside the screen" do
        open_map
        expect(topic_map_page.has_map_below_button?).to eq(true)
      end

      include_examples "a map that opens and closes"
    end

    it "says when the map can't be loaded, and opens the next time" do
      page.driver.with_browser_page do |browser_page|
        browser_page.route(/leaflet/, ->(route, _) { route.abort })
        page.visit(topic.relative_url)
        find(".location-topic-map button").click
        expect(page).to have_css(".locations-map", text: I18n.t("js.map.not_loaded"))
        browser_page.unroute(/leaflet/)
      end

      find(outside).click
      expect(topic_map_page.has_no_map?).to eq(true)
      find(".location-topic-map button").click
      expect(topic_map_page.has_small_map?).to eq(true)
      expect(page).to have_no_text(I18n.t("js.map.not_loaded"))
    end
  end

  context "with the map on a profile" do
    fab!(:user) { Fabricate(:user, name: "Made Up Member") }

    let(:outside) { ".user-profile-names" }

    before do
      SiteSetting.location_users_map = true
      UserCustomField.create!(
        user_id: user.id,
        name: "geo_location",
        value: {
          lat: "12.9716",
          lon: "77.5946",
          address: "Paris, France",
          city: "Paris",
          country: "France",
          level: "town",
        }.to_json,
      )
    end

    def open_map
      page.visit("/u/#{user.username}/summary")
      find(".btn-show-map").click
      expect(topic_map_page.has_small_map?).to eq(true)
    end

    include_examples "a map that opens and closes"

    context "when on a phone", mobile: true do
      include_examples "a map that opens and closes"
    end

    it "has no full-screen button on the user card" do
      topic = Fabricate(:topic, user: user)
      Fabricate(:post, topic: topic, user: user)
      page.visit(topic.relative_url)
      find("a[data-user-card='#{user.username}']", match: :first).click
      find("#user-card .btn-show-map").click

      expect(topic_map_page.has_small_map?).to eq(true)
      expect(page).to have_no_css("#user-card .map-expand")
    end
  end
end
