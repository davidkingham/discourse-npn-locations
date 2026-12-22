# frozen_string_literal: true
require "rails_helper"

RSpec.describe "User profile and user card location visibility" do
  fab!(:user_with_location, :user)
  fab!(:admin)

  let(:geo_location) do
    {
      "lat" => "51.5073219",
      "lon" => "-0.1276474",
      "address" => "London, Greater London, England, United Kingdom",
      "countrycode" => "gb",
      "city" => "London",
      "state" => "England",
      "country" => "United Kingdom",
      "postalcode" => "",
      "type" => "city",
    }
  end

  before do
    SiteSetting.location_enabled = true
    SiteSetting.location_users_map = true
    SiteSetting.location_user_profile_format = "city|countrycode"

    UserCustomField.create!(
      user_id: user_with_location.id,
      name: "geo_location",
      value: geo_location.to_json,
    )

    sign_in(admin)
  end

  describe "user profile page" do
    it "shows geo location in the replace-location section" do
      page.visit("/u/#{user_with_location.username}")

      expect(page).to have_css(".replace-location .user-profile-location", visible: true, wait: 5)
      expect(page).to have_css(
        ".replace-location .user-profile-location .location-label",
        visible: true,
        wait: 5,
      )
    end

    it "hides the native location field when user has a native location set" do
      user_with_location.user_profile.update!(location: "Some Native Location")

      page.visit("/u/#{user_with_location.username}")

      # Plugin's geo location should be visible inside .replace-location
      expect(page).to have_css(".replace-location .user-profile-location", visible: true, wait: 5)

      # Native .user-profile-location outside .replace-location should be hidden
      # (CSS rule: .user-profile-location { display: none })
      expect(page).to have_no_css(
        ".location-and-website > div.user-profile-location",
        visible: true,
      )
    end

    it "shows website in the replace-location section when user has a website" do
      user_with_location.user_profile.update!(website: "https://example.com")

      page.visit("/u/#{user_with_location.username}")

      expect(page).to have_css(".replace-location .user-profile-website", visible: true, wait: 5)
      expect(page).to have_css(
        ".replace-location .user-profile-website a[href='https://example.com']",
        visible: true,
      )
    end
  end

  describe "user card" do
    fab!(:topic) { Fabricate(:topic, user: user_with_location) }
    fab!(:post_with_location) { Fabricate(:post, topic: topic, user: user_with_location) }

    it "shows geo location in the user card" do
      page.visit("/t/#{topic.slug}/#{topic.id}")

      # Open user card by clicking on the user's username link
      find("a[data-user-card='#{user_with_location.username}']", match: :first).click

      expect(page).to have_css("#user-card", visible: true, wait: 5)

      expect(page).to have_css(
        "#user-card .location-and-website .replace-location .location",
        visible: true,
        wait: 5,
      )
      expect(page).to have_css(
        "#user-card .location-and-website .replace-location .location .location-label",
        visible: true,
      )
    end
  end

  describe "on a phone", mobile: true do
    fab!(:topic) { Fabricate(:topic, user: user_with_location) }
    fab!(:first_post) { Fabricate(:post, topic: topic, user: user_with_location) }

    let(:geo_location) do
      {
        "lat" => "53.2208",
        "lon" => "-4.2008",
        "address" => "Llanfairpwllgwyngyll, Isle of Anglesey, Wales, United Kingdom",
        "countrycode" => "gb",
        "city" => "Llanfairpwllgwyngyll",
        "county" => "Isle of Anglesey",
        "state" => "Wales",
        "country" => "United Kingdom",
        "type" => "city",
      }
    end

    before do
      SiteSetting.location_user_profile_format = "city|county|state|country"
      user_with_location.user_profile.update!(
        website: "https://example.com/a-long-portfolio-address/galleries/wetlands/in-winter",
      )
    end

    # How far the widest of `selector` reaches past either side of `container`.
    def overhang(selector, container)
      page.evaluate_script(<<~JS, selector, container)
        ((selector, container) => {
          const box = document.querySelector(container).getBoundingClientRect();
          const parts = [...document.querySelectorAll(selector)].filter(
            (part) => part.closest(container) && part.offsetParent
          );
          return Math.max(
            ...parts.map((part) => {
              const { left, right } = part.getBoundingClientRect();
              return Math.max(box.left - left, right - box.right);
            })
          );
        })(arguments[0], arguments[1])
      JS
    end

    it "keeps a long place and web address inside the user card" do
      page.visit("/t/#{topic.slug}/#{topic.id}")
      find("a[data-user-card='#{user_with_location.username}']", match: :first).click

      expect(page).to have_css("#user-card .replace-location .location-label", text: "Wales")
      expect(page).to have_css("#user-card .replace-location .website-name")
      expect(
        overhang(".user-location-widget, .location-label, .website-name", "#user-card"),
      ).to be <= 0
    end

    it "keeps a long place and web address inside the profile" do
      page.visit("/u/#{user_with_location.username}/summary")

      expect(page).to have_css(".replace-location .location-label", text: "Wales")
      expect(page).to have_css(".replace-location .user-profile-website")
      expect(
        overhang(
          ".user-location-widget, .location-label, .user-profile-website",
          ".location-and-website",
        ),
      ).to be <= 0
    end
  end
end
