# frozen_string_literal: true

module ::Locations
  module UserClassExtension
    # The fields that Discourse sends along with members on many pages. A place
    # isn't one of them, see Town.shown.
    def allowed_user_custom_fields(guardian)
      super - [Town::FIELD]
    end
  end
end
