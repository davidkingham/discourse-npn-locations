import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { array } from "@ember/helper";
import { action, get, set } from "@ember/object";
import { service } from "@ember/service";
import icon from "discourse/helpers/d-icon";
import { i18n } from "discourse-i18n";
import LocationSelector from "../../components/location-selector";

export default class UserCustomPrefsMapLocation extends Component {
  @service siteSettings;

  @tracked error = null;

  // The place that was picked here ("" when cleared), or else the saved one.
  // `custom_fields` only holds it after a pick, so other preferences are saved
  // without it.
  get location() {
    const { model } = this.args;
    const picked = get(model, "custom_fields.geo_location");

    if (picked === undefined) {
      return get(model, "geo_location") || null;
    }
    return picked ? JSON.parse(picked) : null;
  }

  get warning() {
    return this.siteSettings.location_users_visible_to_guests
      ? "user.map_location.warning_public"
      : "user.map_location.warning";
  }

  @action
  searchError(error) {
    this.error = error;
  }

  @action
  updateLocation(location) {
    this.error = null;

    // Normalize clears
    if (
      location == null ||
      location === "" ||
      (typeof location === "object" && Object.keys(location).length === 0)
    ) {
      set(this.args.model, "custom_fields.geo_location", "");
      return;
    }

    // Store as JSON string (server-friendly)
    const value =
      typeof location === "string" ? location : JSON.stringify(location);
    set(this.args.model, "custom_fields.geo_location", value);
  }

  <template>
    {{#if this.siteSettings.location_users_map}}
      <div class="user-location-selector">
        <div class="control-group">
          <label class="control-label">{{i18n
              "user.map_location.title"
            }}</label>
          <div class="controls location-selector-container">
            <LocationSelector
              @location={{this.location}}
              @onChangeCallback={{this.updateLocation}}
              class="input-xxlarge location-selector"
              @searchError={{this.searchError}}
              @context={{this.context}}
              @geoAttrs={{array}}
              @showType={{false}}
              @coarse={{true}}
            />
          </div>

          <div class="user-location-warning">
            {{#if this.error}}
              {{this.error}}
            {{else}}
              {{icon "circle-exclamation"}}
              {{i18n this.warning}}
            {{/if}}
          </div>
        </div>
      </div>
    {{/if}}
  </template>
}
