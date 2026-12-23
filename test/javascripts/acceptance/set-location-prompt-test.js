import { click, visit } from "@ember/test-helpers";
import { test } from "qunit";
import { acceptance } from "discourse/tests/helpers/qunit-helpers";

const PROMPT = ".set-location-prompt";

acceptance("Set location prompt | lists and discussions", function (needs) {
  needs.user();
  needs.settings({ location_enabled: true, location_prompt_enabled: true });

  test("it leaves a discussion alone and is back on the list", async function (assert) {
    await visit("/latest");
    assert.dom(PROMPT).exists("on the list");

    await visit("/t/internationalization-localization/280");
    assert.dom("#topic-title").exists();
    assert.dom(PROMPT).doesNotExist("in the discussion");

    await visit("/t/internationalization-localization/280/2");
    assert.dom(PROMPT).doesNotExist("at a reply");

    await visit("/latest");
    assert.dom(PROMPT).exists("back on the list");
  });

  test("Maybe later in the list still holds after a discussion", async function (assert) {
    await visit("/latest");
    await click(".set-location-prompt__dismiss");
    await visit("/t/internationalization-localization/280");
    await visit("/latest");
    assert.dom(PROMPT).doesNotExist();
  });
});
