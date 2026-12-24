import Component from "@glimmer/component";
import { LinkTo } from "@ember/routing";
import { service } from "@ember/service";
import getUrl from "discourse/lib/get-url";
import { i18n } from "discourse-i18n";
import LocationsMap from "../../components/locations-map";
import { canSeeUsersMap } from "../../lib/users-map";

export default class UsersMap extends Component {
  @service currentUser;
  @service siteSettings;

  loginUrl = getUrl("/login");

  get showMap() {
    return this.currentUser || canSeeUsersMap(this.siteSettings, null);
  }

  <template>
    <div class="container users-nav">
      <ul class="nav nav-pills">
        <li>
          <LinkTo @route="users">
            {{i18n "directory.list.title"}}
          </LinkTo>
        </li>
        <li>
          <LinkTo @route="locations.users-map">
            {{i18n "directory.map.title"}}
          </LinkTo>
        </li>
        {{#if this.showMap}}
          <li>
            <a
              href="/my/preferences/profile"
              title={{i18n "directory.map.user_prefs_link.title"}}
            >{{i18n "directory.map.user_prefs_link.text"}}</a>
          </li>
        {{/if}}
      </ul>
    </div>
    {{#if this.showMap}}
      <div class="users-map-container">
        <div class="map-component map-container">
          <LocationsMap @mapType="userList" />
        </div>
      </div>
    {{else}}
      <div class="container users-map-guests">
        <p>{{i18n "directory.map.guests"}}</p>
        <a class="btn btn-primary" href={{this.loginUrl}}>{{i18n "log_in"}}</a>
      </div>
    {{/if}}
  </template>
}
