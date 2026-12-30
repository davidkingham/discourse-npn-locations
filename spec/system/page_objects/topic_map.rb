# frozen_string_literal: true

module PageObjects
  module Pages
    class TopicMap < PageObjects::Pages::Base
      def visit_general
        page.visit("/map")
        self
      end

      def visit_category(category, filter: nil, scope: nil)
        path = "/c/#{category.slug}/#{category.id}"
        path = "#{path}/#{scope}" if scope
        path = "#{path}/l/#{filter}" if filter

        page.visit(path)
        self
      end

      def search(text)
        find(".map-search input[type='text']").set(text)
        self
      end

      def choose_search_type(label)
        find(".search-filter-type label", text: label).click
        self
      end

      def expand
        find(".map-expand").click
        self
      end

      def compress
        find(".locations-map.expanded .map-expand").click
        # the map redraws its markers two frames after it shrinks
        page.evaluate_async_script(<<~JS)
          const done = arguments[0];
          let frames = 0;
          const tick = () => (++frames > 3 ? done() : requestAnimationFrame(tick));
          tick();
        JS
        self
      end

      def has_search_inside_map?
        try_until_success do
          expect(
            page.evaluate_script(<<~JS),
              (() => {
                const map = document.querySelector("#locations-map").getBoundingClientRect();
                return (
                  document.documentElement.scrollWidth <= window.innerWidth &&
                  [...document.querySelectorAll(".map-search input, .map-search label")].every((el) => {
                    const { left, right, top } = el.getBoundingClientRect();
                    return left >= map.left && right <= map.right && top >= map.top;
                  })
                );
              })()
            JS
          ).to eq(true)
        end
        true
      end

      def has_map_below_header?
        try_until_success do
          expect(
            page.evaluate_script(<<~JS),
              document.querySelector(".locations-map.expanded")?.getBoundingClientRect().top >=
                document.querySelector(".d-header").getBoundingClientRect().bottom - 1
            JS
          ).to eq(true)
        end
        true
      end

      def has_uncovered_header?
        page.evaluate_script(<<~JS)
          (() => {
            const header = document.querySelector(".d-header");
            const { left, width, bottom } = header.getBoundingClientRect();
            return [0.1, 0.3, 0.5, 0.7, 0.9].every((part) =>
              header.contains(document.elementFromPoint(left + width * part, bottom - 4))
            );
          })()
        JS
      end

      def has_map_below_button?
        try_until_success do
          expect(
            page.evaluate_script(<<~JS),
              (() => {
                const map = document.querySelector(".locations-map").getBoundingClientRect();
                const button = document.querySelector(".location-topic-map button");
                const { bottom } = button.getBoundingClientRect();
                return (
                  map.top >= bottom &&
                  map.top <= bottom + 20 &&
                  map.left >= 0 &&
                  map.right <= window.innerWidth &&
                  map.height >= 200 &&
                  map.height <= window.innerHeight / 2 + 2 &&
                  document.documentElement.scrollWidth <= window.innerWidth
                );
              })()
            JS
          ).to eq(true)
        end
        true
      end

      def has_map?
        page.has_css?(".map-component.map-container", wait: 10) &&
          page.has_css?(".locations-map .leaflet-container", wait: 10)
      end

      def has_small_map?
        page.has_css?(".locations-map:not(.expanded) .leaflet-container", wait: 10)
      end

      def has_no_map?
        page.has_no_css?(".locations-map", wait: 10)
      end

      def has_empty_search_message?
        page.has_css?(".map-search [role='status']", text: I18n.t("js.search.no_results"))
      end

      def has_no_empty_search_message?
        page.has_no_css?(".map-search [role='status']", text: I18n.t("js.search.no_results"))
      end

      def has_marker_count?(count)
        page.has_css?(".leaflet-marker-icon", count: count, wait: 10)
      end

      def has_topic_tooltip?(title)
        page.has_css?(".topic-title-map-tooltip", text: title, wait: 10)
      end

      def has_no_topic_tooltip?(title)
        page.has_no_css?(".topic-title-map-tooltip", text: title, wait: 10)
      end
    end
  end
end
