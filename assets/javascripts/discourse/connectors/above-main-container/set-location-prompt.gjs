import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import icon from "discourse/helpers/d-icon";
import { ajax } from "discourse/lib/ajax";
import { i18n } from "discourse-i18n";
import LocationSelector from "../../components/location-selector";

const DISMISS_KEY = "npn_location_prompt_dismissed_at";
const DAY_MS = 24 * 60 * 60 * 1000;
const SNOOZE_MS = 30 * DAY_MS;
// Not a week: someone who visits every second week would always meet the same
// banner.
const TURN_MS = 4 * DAY_MS;
// Discussions, so a member sees the photograph they just posted, and pages that
// ask for a place or a photo themselves or start with a form. `setup` and
// `submit` come from discourse-npn-submissions. Keep the same list in the photo
// banner (see below), or it takes this one's place on these pages.
const QUIET_PAGES = ["preferences", "setup", "submit", "topic"];
// UI-only keys the selector attaches to results; not part of the stored location.
const NON_GEO_KEYS = ["id", "geoAttrs", "showType", "provider"];

// Site-wide banner prompting logged-in users with no saved location to add one,
// so the users map stays current. Lets them set it inline via the geocoded
// LocationSelector.
//
// discourse-npn-full-name-usernames asks for a profile photo in the same spot.
// When a member would get both banners, its stylesheet shows one: this one, or
// the photo's while this one has the class `--yields`.
export default class SetLocationPrompt extends Component {
  @service currentUser;
  @service keyValueStore;
  @service router;
  @service siteSettings;

  @tracked selectedGeo = null;
  @tracked saving = false;
  @tracked error = null;
  @tracked dismissedAt = Number(this.keyValueStore.get(DISMISS_KEY)) || 0;

  // These two read with `get`, because a plain read doesn't notice the `set`
  // after saving, and the banner would stay until the next page load.
  get hasLocation() {
    const geo = this.currentUser?.get("geo_location");
    return Boolean(geo && typeof geo === "object" && Object.keys(geo).length);
  }

  get optedOut() {
    return Boolean(this.currentUser?.get("dismissed_location_prompt"));
  }

  // The User API Key pages are where a member authorizes the NPN app. A banner
  // here sits above the Authorize button and gets mistaken for the page, so
  // these routes stay clear.
  get onApiKeyPage() {
    return this.router.currentRouteName?.startsWith("user-api-key") ?? false;
  }

  get onQuietPage() {
    return QUIET_PAGES.includes(this.router.currentRouteName?.split(".")[0]);
  }

  // "Maybe later" hides the banner for 30 days in this browser.
  get snoozed() {
    return Date.now() - this.dismissedAt < SNOOZE_MS;
  }

  // Every other turn goes to the photo banner. The turns follow the calendar, so
  // they hold after signing out, on every device, and when a browser clears its
  // storage.
  get yields() {
    return Math.floor(Date.now() / TURN_MS) % 2 === 1;
  }

  get shouldShow() {
    return (
      this.siteSettings.location_prompt_enabled &&
      this.currentUser &&
      !this.onApiKeyPage &&
      !this.onQuietPage &&
      !this.hasLocation &&
      !this.optedOut &&
      !this.snoozed
    );
  }

  get canSave() {
    return Boolean(
      this.selectedGeo?.lat && this.selectedGeo?.lon && !this.saving
    );
  }

  get disabled() {
    return !this.canSave;
  }

  @action
  onSelect(location) {
    this.error = null;
    this.selectedGeo = location || null;
  }

  async updateCustomFields(fields) {
    await ajax(`/u/${this.currentUser.username}.json`, {
      type: "PUT",
      data: { custom_fields: fields },
    });
  }

  @action
  async save() {
    if (!this.canSave) {
      return;
    }
    this.saving = true;
    this.error = null;

    const clean = { ...this.selectedGeo };
    NON_GEO_KEYS.forEach((k) => delete clean[k]);

    try {
      await this.updateCustomFields({ geo_location: JSON.stringify(clean) });
      // Flips hasLocation -> banner hides; also drives flags immediately.
      this.currentUser.set("geo_location", clean);
    } catch {
      this.error = i18n("location.set_location_prompt.error");
    } finally {
      this.saving = false;
    }
  }

  @action
  async dontRemind() {
    this.saving = true;
    this.error = null;

    try {
      await this.updateCustomFields({ dismissed_location_prompt: true });
      // Persists across sessions/devices -> banner stays hidden.
      this.currentUser.set("dismissed_location_prompt", true);
    } catch {
      this.error = i18n("location.set_location_prompt.error");
    } finally {
      this.saving = false;
    }
  }

  @action
  dismiss() {
    this.dismissedAt = Date.now();
    this.keyValueStore.set({
      key: DISMISS_KEY,
      value: String(this.dismissedAt),
    });
  }

  <template>
    {{#if this.shouldShow}}
      <div class="set-location-prompt alert {{if this.yields '--yields'}}">
        <div class="set-location-prompt__text">
          <h2 class="set-location-prompt__title">
            {{icon "location-dot"}}
            {{i18n "location.set_location_prompt.title"}}
          </h2>
          <p class="set-location-prompt__message">
            {{i18n "location.set_location_prompt.message"}}
          </p>
        </div>

        <div class="set-location-prompt__form">
          <div class="set-location-prompt__field-row">
            <LocationSelector
              @location={{this.selectedGeo}}
              @onChangeCallback={{this.onSelect}}
              @showType={{false}}
              @coarse={{true}}
              @placeholder={{i18n "location.set_location_prompt.placeholder"}}
              class="set-location-prompt__selector"
            />
            <button
              type="button"
              class="btn btn-primary set-location-prompt__save"
              disabled={{this.disabled}}
              {{on "click" this.save}}
            >
              {{if
                this.saving
                (i18n "location.set_location_prompt.saving")
                (i18n "location.set_location_prompt.save")
              }}
            </button>
          </div>
          <span class="set-location-prompt__helper">
            {{i18n "location.set_location_prompt.helper"}}
          </span>
        </div>

        {{#if this.error}}
          <div class="set-location-prompt__error">{{this.error}}</div>
        {{/if}}

        <div class="set-location-prompt__dismiss-row">
          <button
            type="button"
            class="btn btn-flat set-location-prompt__dismiss"
            {{on "click" this.dismiss}}
          >
            {{i18n "location.set_location_prompt.dismiss"}}
          </button>
          <span
            class="set-location-prompt__dismiss-sep"
            aria-hidden="true"
          >·</span>
          <button
            type="button"
            class="btn btn-flat set-location-prompt__opt-out"
            disabled={{this.saving}}
            {{on "click" this.dontRemind}}
          >
            {{i18n "location.set_location_prompt.dont_remind"}}
          </button>
        </div>
      </div>
    {{/if}}
  </template>
}
