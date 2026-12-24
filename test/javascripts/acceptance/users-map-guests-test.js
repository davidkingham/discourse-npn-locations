import { visit } from "@ember/test-helpers";
import { test } from "qunit";
import { acceptance } from "discourse/tests/helpers/qunit-helpers";

const MAP_LINK = ".sidebar-section-link[data-link-name='users map']";

acceptance("Users map | guest", function (needs) {
  needs.settings({
    location_users_map: true,
    enable_user_directory: true,
    navigation_menu: "sidebar",
  });

  needs.pretender((server, helper) => {
    server.get("/directory_items", () =>
      helper.response({ directory_items: [], meta: {} })
    );
  });

  test("asks to log in, and has no link to the map", async function (assert) {
    await visit("/locations/users_map");

    assert.dom(".users-map-guests a[href='/login']").exists();
    assert.dom(".users-map-container").doesNotExist();
    assert.dom(MAP_LINK).doesNotExist();
  });
});

acceptance("Users map | guest, when towns are public", function (needs) {
  needs.settings({
    location_users_map: true,
    location_users_visible_to_guests: true,
    enable_user_directory: true,
    navigation_menu: "sidebar",
  });

  needs.pretender((server, helper) => {
    server.get("/directory_items", () =>
      helper.response({ directory_items: [], meta: {} })
    );
  });

  test("shows the map", async function (assert) {
    await visit("/locations/users_map");

    assert.dom(".users-map-container").exists();
    assert.dom(".users-map-guests").doesNotExist();
    assert.dom(MAP_LINK).exists();
  });
});
