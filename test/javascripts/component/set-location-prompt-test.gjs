import { getOwner } from "@ember/owner";
import { click, fillIn, render } from "@ember/test-helpers";
import { module, test } from "qunit";
import sinon from "sinon";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import pretender, { response } from "discourse/tests/helpers/create-pretender";
import SetLocationPrompt from "discourse/plugins/discourse-npn-locations/discourse/connectors/above-main-container/set-location-prompt";

const PROMPT = ".set-location-prompt";
const DISMISS_KEY = "npn_location_prompt_dismissed_at";
const DAY_MS = 24 * 60 * 60 * 1000;

module(
  "Discourse Locations | Component | set-location-prompt",
  function (hooks) {
    setupRenderingTest(hooks);

    hooks.beforeEach(function () {
      this.siteSettings.location_prompt_enabled = true;
      this.store = getOwner(this).lookup("service:key-value-store");
      this.store.remove(DISMISS_KEY);
      this.router = getOwner(this).lookup("service:router");
    });

    hooks.afterEach(function () {
      this.store.remove(DISMISS_KEY);
    });

    test("it goes away once a place is saved", async function (assert) {
      pretender.get("/locations/search", () =>
        response({
          locations: [
            {
              lat: "44.6",
              lon: "-124.0",
              address: "Example Park, Exampleton, United States",
              city: "Exampleton",
              country: "United States",
            },
          ],
        })
      );
      let sent;
      pretender.put("/u/eviltrout.json", ({ requestBody }) => {
        sent = new URLSearchParams(requestBody).get(
          "custom_fields[geo_location]"
        );
        return response({ success: "OK" });
      });

      await render(<template><SetLocationPrompt /></template>);
      await fillIn(".location-selector-inline__input", "Exampleton");
      await click(".location-selector-inline__result");
      await click(".set-location-prompt__save");

      assert.dom(PROMPT).doesNotExist();
      assert.deepEqual(JSON.parse(sent), {
        address: "Exampleton, United States",
        city: "Exampleton",
        country: "United States",
      });
    });

    test("it goes away after Don't ask again", async function (assert) {
      pretender.put("/u/:username.json", () => response({ success: "OK" }));

      await render(<template><SetLocationPrompt /></template>);
      await click(".set-location-prompt__opt-out");

      assert.dom(PROMPT).doesNotExist();
    });

    test("Maybe later hides it, also after a reload", async function (assert) {
      await render(<template><SetLocationPrompt /></template>);
      assert.dom(PROMPT).exists();

      await click(".set-location-prompt__dismiss");
      assert.dom(PROMPT).doesNotExist();

      await render(<template><SetLocationPrompt /></template>);
      assert.dom(PROMPT).doesNotExist();
    });

    test("it returns 30 days after Maybe later", async function (assert) {
      this.store.set({ key: DISMISS_KEY, value: Date.now() - 29 * DAY_MS });
      await render(<template><SetLocationPrompt /></template>);
      assert.dom(PROMPT).doesNotExist();

      this.store.set({ key: DISMISS_KEY, value: Date.now() - 31 * DAY_MS });
      await render(<template><SetLocationPrompt /></template>);
      assert.dom(PROMPT).exists();
    });

    test("it lets the photo banner go first every other four days", async function (assert) {
      const start = new Date("2027-01-06").getTime();
      const clock = sinon.useFakeTimers({ now: start, toFake: ["Date"] });
      const yields = [];

      for (let day = 0; day < 16; day += 2) {
        clock.setSystemTime(start + day * DAY_MS);
        await render(<template><SetLocationPrompt /></template>);
        yields.push(document.querySelector(PROMPT).matches(".--yields"));
      }

      assert.deepEqual(yields, [
        false,
        false,
        true,
        true,
        false,
        false,
        true,
        true,
      ]);
    });

    test("it stays off discussions and pages with a form", async function (assert) {
      const route = sinon.stub(this.router, "currentRouteName");

      route.value("discovery.latest");
      await render(<template><SetLocationPrompt /></template>);
      assert.dom(PROMPT).exists();

      for (const name of [
        "topic.fromParams",
        "topic.fromParamsNear",
        "setup",
        "submit",
        "preferences.account",
      ]) {
        route.value(name);
        await render(<template><SetLocationPrompt /></template>);
        assert.dom(PROMPT).doesNotExist(name);
      }
    });
  }
);
