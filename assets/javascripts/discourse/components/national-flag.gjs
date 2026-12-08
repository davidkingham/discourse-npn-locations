import Component from "@glimmer/component";
import { service } from "@ember/service";

const FLAG_IMAGE_VERSION = 2;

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

  // Bump FLAG_IMAGE_VERSION whenever the flag images change, so browsers
  // and the CDN fetch the new files instead of serving cached old ones.
  get fileName() {
    return (
      "/plugins/discourse-npn-locations/images/nationalflags/" +
      this.code +
      ".png?v=" +
      FLAG_IMAGE_VERSION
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
