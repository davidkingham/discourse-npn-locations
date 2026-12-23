import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { hash } from "@ember/helper";
import { action } from "@ember/object";
import { service } from "@ember/service";
import DButton from "discourse/components/d-button";
import icon from "discourse/helpers/d-icon";
import dCloseOnClickOutside from "discourse/ui-kit/modifiers/d-close-on-click-outside";
import { geoLocationFormat } from "../lib/location-utilities";
import LocationFlags from "./location-flags";
import LocationsMap from "./locations-map";

export default class LocationMapComponent extends Component {
  @service siteSettings;
  @service site;

  @tracked showMap = false;

  get mapButtonLabel() {
    return `location.geo.${this.showMap ? "hide" : "show"}_map`;
  }

  // The card holds fixed elements inside itself, so its map can't fill the screen
  get isCard() {
    return this.args.formFactor === "card";
  }

  get showMapButtonLabel() {
    return !this.isCard && !this.site.mobileView;
  }

  get parsedGeoLocation() {
    const raw = this.args.user?.geo_location;

    if (!raw || raw === "{}") {
      return null;
    }

    if (typeof raw === "object") {
      return Object.keys(raw).length ? raw : null;
    }

    return null;
  }

  get userLocation() {
    const geo = this.parsedGeoLocation;
    let locationText = "";

    if (geo) {
      const format = this.siteSettings.location_user_profile_format.split("|");
      const opts = {};

      if (format.length && format[0]) {
        opts.geoAttrs = format;
        locationText = geoLocationFormat(geo, this.site.country_codes, opts);
      } else {
        locationText = geo.address;
      }
    }

    return locationText;
  }

  get canShowMap() {
    return !document.querySelector(".leaflet-container");
  }

  @action
  toggleMap() {
    this.showMap = !this.showMap;
  }

  @action
  closeMap() {
    this.showMap = false;
  }

  <template>
    <div
      class="user-location-widget"
      {{dCloseOnClickOutside this.closeMap (hash event="click")}}
    >
      {{#if this.showMap}}
        <div class="map-container small">
          <LocationsMap
            @mapType="user"
            @user={{@user}}
            @disableExpand={{this.isCard}}
          />
        </div>
      {{/if}}
      <div class="map-wrapper">
        <DButton
          class="widget-button btn btn-default btn-show-map btn-small btn-icon-text btn-transparent"
          @action={{this.toggleMap}}
        >
          {{icon "location-dot"}}
          <div class="location-label">
            {{this.userLocation}}
          </div>
          <LocationFlags @geoLocation={{this.parsedGeoLocation}} />
        </DButton>
      </div>
    </div>
  </template>
}
