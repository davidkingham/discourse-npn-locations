# frozen_string_literal: true
# name: discourse-npn-locations
# about: Tools for handling locations in Discourse (NPN fork of discourse-locations)
# version: 7.2.0-npn.19
# authors: Robert Barrow, Angus McLeod (fork maintained by David Kingham)
# contact_emails: david@exploringexposure.com
# url: https://github.com/davidkingham/discourse-npn-locations

enabled_site_setting :location_enabled

module ::Locations
  PLUGIN_NAME = "discourse-npn-locations"
end

require_relative "lib/locations/engine"

register_asset "stylesheets/common/locations.scss"
register_asset "stylesheets/desktop/locations.scss", :desktop
register_asset "stylesheets/mobile/locations.scss", :mobile
register_asset "lib/leaflet/leaflet.css"
register_asset "lib/leaflet/leaflet.js"
register_asset "lib/leaflet/leaflet.markercluster.js"
register_asset "lib/leaflet/MarkerCluster.css"
register_asset "lib/leaflet/MarkerCluster.Default.css"

Discourse.top_menu_items.push(:map)
Discourse.anonymous_top_menu_items.push(:map)
Discourse.filters.push(:map)
Discourse.anonymous_filters.push(:map)

gem "geocoder", "1.8.6"

if respond_to?(:register_svg_icon)
  register_svg_icon "far-map"
  register_svg_icon "info"
  register_svg_icon "expand"
  register_svg_icon "location-crosshairs"
  register_svg_icon "user-group"
end

add_admin_route "location.admin.region_groups.title", "npn-locations"

after_initialize do
  # /lib/locations is autoloaded
  %w[
    ../app/models/location_country_default_site_setting.rb
    ../app/models/location_geocoding_language_site_setting.rb
    ../app/models/locations/user_location.rb
    ../app/models/locations/place_copy.rb
    ../app/models/locations/topic_location.rb
    ../app/serializers/locations/geo_location_serializer.rb
    ../app/controllers/locations/geocode_controller.rb
    ../app/controllers/locations/users_map_controller.rb
    ../app/controllers/locations/regions_controller.rb
    ../app/controllers/locations/admin/region_groups_controller.rb
    ../lib/users_map.rb
  ].each { |path| load File.expand_path(path, __FILE__) }

  require_relative "app/jobs/regular/locate_member_town"
  require_relative "app/jobs/scheduled/locate_member_towns"

  def Locations.parse_geo_location(val)
    return nil if val.blank?

    # Some old places were stored as JSON inside a JSON string.
    2.times { val = JSON.parse(val) if val.is_a?(String) }
    val if val.is_a?(Hash) && val.present?
  rescue JSON::ParserError
    nil
  end

  Category.register_custom_field_type("location", :json)
  Category.register_custom_field_type("location_enabled", :boolean)
  Category.register_custom_field_type("location_topic_status", :boolean)
  Category.register_custom_field_type("location_map_filter_closed", :boolean)

  add_to_class(:category, :location) do
    if self.custom_fields["location"]
      if self.custom_fields["location"].is_a?(String)
        begin
          JSON.parse(self.custom_fields["location"])
        rescue JSON::ParserError => e
          puts e.message
        end
      elsif self.custom_fields["location"].is_a?(Hash)
        self.custom_fields["location"]
      else
        nil
      end
    else
      nil
    end
  end

  module LocationsSiteSettingExtension
    def type_hash(name)
      if name == :top_menu
        @choices[name].push("map") if @choices[name].exclude?("map")
      end
      super(name)
    end
  end

  require_dependency "site_settings/type_supervisor"
  class SiteSettings::TypeSupervisor
    prepend LocationsSiteSettingExtension
  end

  %w[
    location
    location_enabled
    location_topic_status
    location_map_filter_closed
  ].each do |key|
    if Site.respond_to? :preloaded_category_custom_fields
      Site.preloaded_category_custom_fields << key
    end
  end

  Topic.register_custom_field_type("location", :json)
  Topic.register_custom_field_type("has_geo_location", :boolean)
  add_to_class(:topic, :location) { self.custom_fields["location"] }

  add_to_serializer(
    :topic_view,
    :location,
    include_condition: -> { object.topic.location.present? }
  ) { object.topic.location }

  # Use the reload-safe plugin API so "location" survives dev-mode class reloads
  # (a plain `TopicList.preloaded_custom_fields << ...` is wiped when the
  # TopicList class reloads, causing HasCustomFields::NotPreloadedError in lists).
  if respond_to?(:add_preloaded_topic_list_custom_field)
    add_preloaded_topic_list_custom_field("location")
  elsif TopicList.respond_to?(:preloaded_custom_fields)
    TopicList.preloaded_custom_fields << "location"
  end
  add_to_serializer(
    :topic_list_item,
    :location,
    include_condition: -> { object.location.present? }
  ) { object.location }

  if defined?(register_editable_user_custom_field)
    register_editable_user_custom_field("geo_location")
  end

  if User.respond_to? :preloaded_custom_fields
    User.preloaded_custom_fields << "geo_location"
  end

  # A member's place goes out only through `Locations::Town.shown`. So it stays
  # off the lists of public fields that Discourse sends along by itself, also
  # when an admin adds it to `public_user_custom_fields`.
  reloadable_patch do
    ::User.singleton_class.prepend(Locations::UserClassExtension)
    ::User.has_one :location_town, class_name: "Locations::UserLocation"
  end
  register_user_cards_preloaded_custom_field(Locations::Town::FIELD)

  public_fields = SiteSetting.public_user_custom_fields.split("|")
  if public_fields.delete(Locations::Town::FIELD)
    SiteSetting.public_user_custom_fields = public_fields.join("|")
  end

  add_to_serializer(:user, :geo_location, respect_plugin_enabled: false) do
    Locations::Town.shown(object, scope)
  end

  # Exposed on the current user so the "set your location" prompt can tell
  # whether the logged-in user already has a location.
  add_to_serializer(:current_user, :geo_location, respect_plugin_enabled: false) do
    Locations::Town.shown(object, scope)
  end

  # Per-user permanent opt-out of the "set your location" prompt, for users who
  # don't want to share a location. Persists across devices (unlike "Maybe
  # later", which hides it for 30 days in one browser).
  User.register_custom_field_type("dismissed_location_prompt", :boolean)
  if defined?(register_editable_user_custom_field)
    register_editable_user_custom_field("dismissed_location_prompt")
  end
  if User.respond_to?(:preloaded_custom_fields)
    User.preloaded_custom_fields << "dismissed_location_prompt"
  end
  add_to_serializer(
    :current_user,
    :dismissed_location_prompt,
    respect_plugin_enabled: false
  ) { object.custom_fields["dismissed_location_prompt"] }

  # Per-user permanent opt-out of the "join a chapter near you" suggestion.
  User.register_custom_field_type("dismissed_region_suggestion", :boolean)
  if defined?(register_editable_user_custom_field)
    register_editable_user_custom_field("dismissed_region_suggestion")
  end
  if User.respond_to?(:preloaded_custom_fields)
    User.preloaded_custom_fields << "dismissed_region_suggestion"
  end
  add_to_serializer(
    :current_user,
    :dismissed_region_suggestion,
    respect_plugin_enabled: false
  ) { object.custom_fields["dismissed_region_suggestion"] }

  # Regional-group coverage: a JSON array of center+radius points
  # ([{ "lat", "lon", "radius" (km), "label" }, ...]) stored on the group, used
  # to suggest/join nearby chapters and to draw the regions map.
  Group.register_custom_field_type("region_locations", :json)
  if Group.respond_to?(:preloaded_custom_fields)
    Group.preloaded_custom_fields << "region_locations"
  end
  add_to_class(:group, :region_locations) do
    raw = custom_fields["region_locations"]
    next [] if raw.blank?
    parsed = raw.is_a?(String) ? (JSON.parse(raw) rescue nil) : raw
    parsed.is_a?(Array) ? parsed : []
  end

  add_to_serializer(
    :user_card,
    :geo_location,
    include_condition: -> { Locations::Town.shown(object, scope).present? }
  ) { Locations::Town.shown(object, scope) }

  # Where Discourse sends the public fields with a post. It would leave them out
  # when there are none on its list.
  add_to_serializer(
    :post,
    :user_custom_fields,
    respect_plugin_enabled: false,
    include_condition: -> { @topic_view.present? }
  ) do
    fields = object.user&.custom_fields || {}
    public_keys = SiteSetting.public_user_custom_fields.split("|") - [Locations::Town::FIELD]
    town = Locations::Town.shown(object.user, scope, point: false)

    fields.slice(*public_keys).merge({ Locations::Town::FIELD => town }.compact)
  end

  require_dependency "directory_item_serializer"
  class ::DirectoryItemSerializer::UserSerializer
    attributes :geo_location

    def geo_location
      Locations::Town.shown(object, scope)&.to_json
    end

    # Only for the map, see lib/users_map.rb
    def include_geo_location?
      @options[:users_map]
    end
  end

  PostRevisor.track_topic_field(:location) do |tc, location|
    category_supports_locations = tc.topic.category&.custom_fields&.[]("location_enabled")

    if location.present? && category_supports_locations &&
         location = Locations::Helper.parse_location(location.to_unsafe_hash)
      tc.record_change("location", tc.topic.custom_fields["location"], location)
      tc.topic.custom_fields["location"] = location
      tc.topic.custom_fields["has_geo_location"] = location[
        "geo_location"
      ].present?

      Locations::TopicLocationProcess.upsert(tc.topic)
    elsif location.blank?
      tc.topic.custom_fields["location"] = {}
      tc.topic.custom_fields["has_geo_location"] = false
      Locations::TopicLocationProcess.delete(tc.topic.id)
    end
  end

  DiscourseEvent.on(:post_created) do |post, opts, user|
    if post.is_first_post? && opts[:location].present? &&
         post.topic.category&.custom_fields&.[]("location_enabled") &&
         location = Locations::Helper.parse_location(opts[:location])
      topic = post.topic
      topic.custom_fields["location"] = location
      topic.custom_fields["has_geo_location"] = location[
        "geo_location"
      ].present?
      topic.save!
      Locations::TopicLocationProcess.upsert(topic)
    end
  end

  reloadable_patch { ::User.prepend(Locations::UserExtension) }

  # A place has to name a town, state or country. Only those are kept.
  register_modifier(
    :users_controller_update_user_params
  ) do |result, _current_user, params|
    raw = params.dig(:custom_fields, :geo_location)
    next result if raw.nil?

    raw = raw.to_unsafe_h if raw.is_a?(ActionController::Parameters)
    if raw.blank? || raw == "{}"
      place = ""
    elsif town = Locations::Town.names(raw)
      place = town.to_json
    else
      # Preferences sends the stored place along with every other change. One
      # from before, without names, mustn't get in the way of that.
      stored =
        UserCustomField
          .joins(:user)
          .where(name: Locations::Town::FIELD)
          .where(users: { username_lower: User.normalize_username(params[:username]) })
          .pick(:value)
      place = stored if Locations.parse_geo_location(stored) == Locations.parse_geo_location(raw)
      raise Discourse::InvalidParameters.new(I18n.t("location.errors.invalid")) if place.blank?
    end

    result[:custom_fields] ||= {}
    result[:custom_fields][:geo_location] = place
    result
  end

  DiscourseEvent.on(:user_updated) do |*params|
    if SiteSetting.location_enabled
      Locations::UserLocationProcess.sync(params[0].id)
    end
  end

  DiscourseEvent.on(:user_destroyed) do |*params|
    user_id = params[0].id

    Locations::UserLocationProcess.delete(user_id)
  end

  class ::Jobs::AnonymizeUser
    module LocationsEdits
      def make_anonymous
        super
        UserCustomField.where(user_id: @user_id, name: ::Locations::Town::FIELD).delete_all
        ::Locations::UserLocationProcess.delete(@user_id)
      end
    end
    prepend LocationsEdits
  end

  Locations::Geocode.set_up unless Rails.env.test?

  add_model_callback(SiteSetting, :before_save) do
    if name == "location_geocoding_provider"
      Locations::Geocode.set_config(provider: value)
    end
    if name == "location_geocoding_timeout"
      Locations::Geocode.set_config(timeout: value)
    end
  end

  add_to_class(:site, :country_codes) do
    @country_codes ||= Locations::Country.codes
  end

  add_to_serializer(:site, :country_codes, respect_plugin_enabled: false) do
    object.country_codes
  end

  require_dependency "topic_query"
  class ::TopicQuery
    def list_map
      @options[:per_page] = SiteSetting.location_map_max_topics
      create_list(:map) do |topics|
        topics =
          topics.joins(
            "INNER JOIN locations_topic
                               ON locations_topic.topic_id = topics.id"
          )

        Locations::Map.sorted_list_filters.each do |filter|
          topics = filter[:block].call(topics, @options)
        end

        topics
      end
    end
  end

  Locations::Map.add_list_filter do |topics, options|
    category = Category.find(options[:category_id]) if options[:category_id]

    if SiteSetting.location_map_filter_closed ||
         (
           options[:category_id] &&
             category.custom_fields["location_map_filter_closed"]
         )
      topics = topics.where(closed: false)
    end

    topics
  end

  DiscourseEvent.trigger(:locations_ready)
end

on(:custom_wizard_ready) do
  if defined?(CustomWizard) == "constant" && CustomWizard.class == Module
    CustomWizard::Field.register("location", "discourse-npn-locations")
    CustomWizard::Action.register_callback(
      :before_create_topic
    ) do |params, wizard, action, submission|
      if action["add_location"]
        location =
          CustomWizard::Mapper.new(
            inputs: action["add_location"],
            data: submission&.fields_and_meta,
            user: wizard.user
          ).perform

        if location.present?
          location = Locations::Helper.parse_location(location)

          location_params = {}
          location_params["location"] = location
          location_params["has_geo_location"] = location[
            "geo_location"
          ].present?

          params[:topic_opts] ||= {}
          params[:topic_opts][:custom_fields] ||= {}
          params[:topic_opts][:custom_fields].merge!(location_params)
        end
      end

      params
    end
  end
end
