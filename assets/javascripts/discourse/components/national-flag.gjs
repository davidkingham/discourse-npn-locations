import Component from "@glimmer/component";
import { service } from "@ember/service";

export default class NationalFlagComponent extends Component {
  @service site;

  get code() {
    return this.args.countryCode?.toLowerCase();
  }

  // Full country name for the tooltip and alt text, e.g. "United States".
  // Falls back to the code if the name isn't known.
  get countryName() {
    const match = this.site.country_codes?.find(
      (c) => String(c.code ?? "").toLowerCase() === this.code
    );
    return match?.name || this.args.countryCode;
  }

  get fileName() {
    return (
      "/plugins/discourse-npn-locations/images/nationalflags/" +
      this.code +
      ".png"
    );
  }

  <template>
    {{#if this.code}}
      <img
        class="national-flag"
        src={{this.fileName}}
        title={{this.countryName}}
        alt={{this.countryName}}
        loading="lazy"
      />
    {{/if}}
  </template>
}
