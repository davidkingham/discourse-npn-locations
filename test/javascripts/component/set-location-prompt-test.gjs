import { click, fillIn, render } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import pretender, { response } from "discourse/tests/helpers/create-pretender";
import SetLocationPrompt from "discourse/plugins/discourse-npn-locations/discourse/connectors/above-main-container/set-location-prompt";

const PROMPT = ".set-location-prompt";

module(
  "Discourse Locations | Component | set-location-prompt",
  function (hooks) {
    setupRenderingTest(hooks);

    hooks.beforeEach(function () {
      this.siteSettings.location_prompt_enabled = true;
    });

    test("it goes away once a place is saved", async function (assert) {
      pretender.get("/locations/search", () =>
        response({
          locations: [{ lat: "44.6", lon: "-124.0", address: "Exampleton" }],
        })
      );
      pretender.put("/u/:username.json", () => response({ success: "OK" }));

      await render(<template><SetLocationPrompt /></template>);
      await fillIn(".location-selector-inline__input", "Exampleton");
      await click(".location-selector-inline__result");
      await click(".set-location-prompt__save");

      assert.dom(PROMPT).doesNotExist();
    });

    test("it goes away after Don't ask again", async function (assert) {
      pretender.put("/u/:username.json", () => response({ success: "OK" }));

      await render(<template><SetLocationPrompt /></template>);
      await click(".set-location-prompt__opt-out");

      assert.dom(PROMPT).doesNotExist();
    });
  }
);
