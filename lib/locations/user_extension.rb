# frozen_string_literal: true

module ::Locations
  # Members' custom fields are saved through these methods, also by admins
  # and by other plugins.
  module UserExtension
    def save_custom_fields(...)
      place = @custom_fields&.[](Town::FIELD)
      changed = place != @custom_fields_orig&.[](Town::FIELD)
      if changed
        place = Town.to_store(place, @custom_fields_orig&.[](Town::FIELD))
        @custom_fields[Town::FIELD] = place unless place.nil?
      end

      result = super
      locate_town(place) if changed
      result
    end

    def upsert_custom_fields(fields)
      key = fields.keys.find { |name| name.to_s == Town::FIELD }
      return super if key.nil?

      stored = UserCustomField.where(user_id: id, name: Town::FIELD).pick(:value)
      place = Town.to_store(fields[key], stored)
      result = super(fields.merge(key => place))
      locate_town(place)
      result
    end

    def create_singular(name, value, *)
      value = Town.to_store(value, nil) if name.to_s == Town::FIELD
      super
    end

    private

    def locate_town(place)
      return if place.blank? || Town.located?(place)
      Jobs.enqueue(Jobs::LocateMemberTown, user_id: id)
    end
  end
end
