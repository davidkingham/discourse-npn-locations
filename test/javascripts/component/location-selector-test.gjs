import { click, fillIn, render } from "@ember/test-helpers";
import { module, test } from "qunit";
import sinon from "sinon";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import pretender, { response } from "discourse/tests/helpers/create-pretender";
import LocationSelector from "discourse/plugins/discourse-npn-locations/discourse/components/location-selector";

const INPUT = ".location-selector-inline__input";
const RESULT = ".location-selector-inline__result";
const TOWN = {
  address: "Exampleton, Oregon, United States",
  city: "Exampleton",
  state: "Oregon",
  country: "United States",
  countrycode: "us",
};
const PARK = {
  ...TOWN,
  address: "Example Park, Exampleton, Oregon 97000, United States",
  postalcode: "97000",
  lat: 44.6,
  lon: -124,
};

module("Discourse Locations | Component | location-selector", function (hooks) {
  setupRenderingTest(hooks);

  hooks.beforeEach(function () {
    this.asked = [];
    this.picked = null;
    this.onPick = (place) => (this.picked = place);
    pretender.get("/locations/search", ({ queryParams }) => {
      this.asked.push(queryParams["request[query]"] ?? queryParams.request);
      return response({
        locations: [
          { address: "Example Reef", lat: 1, lon: 2 },
          PARK,
          { provider: "mapbox" },
        ],
        provider: "mapbox",
      });
    });
    sinon
      .stub(navigator.geolocation, "getCurrentPosition")
      .callsFake((done) =>
        done({ coords: { latitude: 44.6, longitude: -124 } })
      );
  });

  test("a member's place becomes its town as soon as it's picked", async function (assert) {
    const onPick = this.onPick;
    await render(
      <template>
        <LocationSelector @coarse={{true}} @onChangeCallback={{onPick}} />
      </template>
    );
    await fillIn(INPUT, "example");
    assert
      .dom(RESULT)
      .exists({ count: 1 }, "a place without a town is left out");

    await click(RESULT);
    assert.deepEqual(this.picked, TOWN);
    assert.dom(INPUT).hasValue(TOWN.address);
  });

  test("the location button picks the town with one look-up", async function (assert) {
    const onPick = this.onPick;
    await render(
      <template>
        <LocationSelector @coarse={{true}} @onChangeCallback={{onPick}} />
      </template>
    );
    pretender.get("/locations/search", () => {
      this.asked.push("once");
      return response({ locations: [PARK] });
    });
    await click(".location-current-btn");

    assert.deepEqual(this.picked, TOWN);
    assert.dom(INPUT).hasValue(TOWN.address);
    assert.deepEqual(this.asked, ["once"]);
  });

  test("a topic's place stays as precise as it was picked", async function (assert) {
    const onPick = this.onPick;
    await render(
      <template><LocationSelector @onChangeCallback={{onPick}} /></template>
    );
    await fillIn(INPUT, "example");
    assert.dom(RESULT).exists({ count: 2 });

    await click(`${RESULT}:nth-of-type(2)`);
    assert.deepEqual(this.picked, PARK);
    assert.dom(INPUT).hasValue(PARK.address);
  });
});
