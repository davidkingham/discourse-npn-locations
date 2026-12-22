# frozen_string_literal: true

RSpec.describe "Set location prompt" do
  fab!(:user)

  before do
    SiteSetting.location_enabled = true
    SiteSetting.location_prompt_enabled = true
    sign_in(user)
  end

  it "keeps the search box as wide as its row on a phone", mobile: true do
    page.visit("/latest")

    expect(page).to have_css(".set-location-prompt .location-selector-inline__field")
    overhang = page.evaluate_script(<<~JS)
      (() => {
        const [row, field] = [
          ".set-location-prompt__field-row",
          ".location-selector-inline__field",
        ].map((selector) => document.querySelector(selector).getBoundingClientRect());
        return field.right - row.right;
      })()
    JS
    expect(overhang).to be <= 0
  end
end
