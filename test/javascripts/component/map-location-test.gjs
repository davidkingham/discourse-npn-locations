import { getOwner } from "@ember/owner";
import { click, fillIn, render } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import pretender, { response } from "discourse/tests/helpers/create-pretender";
import MapLocation from "discourse/plugins/discourse-npn-locations/discourse/connectors/user-custom-preferences/map-location";

const INPUT = ".location-selector-inline__input";
const TOWN = {
  address: "Moab, Utah, United States",
  city: "Moab",
  state: "Utah",
  country: "United States",
};

module(
  "Discourse Locations | Component | map-location preference",
  function (hooks) {
    setupRenderingTest(hooks);

    hooks.beforeEach(function () {
      this.siteSettings.location_users_map = true;
      this.model = getOwner(this).lookup("service:store").createRecord("user", {
        username: "someone",
        geo_location: TOWN,
        custom_fields: {},
      });
    });

    test("shows the saved town, and sends it only after a pick", async function (assert) {
      pretender.get("/locations/search", () =>
        response({
          locations: [{ address: "Exampleton", city: "Exampleton", lat: 1 }],
        })
      );
      const model = this.model;

      await render(<template><MapLocation @model={{model}} /></template>);
      assert.dom(INPUT).hasValue(TOWN.address);
      assert.strictEqual(model.custom_fields.geo_location, undefined);

      await fillIn(INPUT, "Exampleton");
      await click(".location-selector-inline__result");
      assert.deepEqual(JSON.parse(model.custom_fields.geo_location), {
        address: "Exampleton",
        city: "Exampleton",
      });
    });

    test("sends an empty place after clearing", async function (assert) {
      const model = this.model;

      await render(<template><MapLocation @model={{model}} /></template>);
      await fillIn(INPUT, "");

      assert.strictEqual(model.custom_fields.geo_location, "");
    });
  }
);
