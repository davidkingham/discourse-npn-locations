# frozen_string_literal: true

module Jobs
  # Adds the point on the map to a town that a member saved. It runs again later
  # when the map service doesn't answer, so saving never has to wait for it.
  class LocateMemberTown < ::Jobs::Base
    sidekiq_options retry: 10

    class NotLocated < StandardError
    end

    def execute(args)
      user = User.find_by(id: args[:user_id])
      return if user.nil?

      field = UserCustomField.where(user_id: user.id, name: ::Locations::Town::FIELD)
      stored = field.pick(:value)
      town = ::Locations::Town.names(stored)
      return if town.nil? || ::Locations::Town.located?(stored)

      result = ::Locations::Town.find(user, town)
      raise NotLocated, "The map service has no answer for a town" if result.nil?

      # Only if the member hasn't saved another place meanwhile.
      field.where(value: stored).update_all(
        value: ::Locations::Town.with_point(town, result).to_json,
        updated_at: Time.zone.now,
      )
      ::Locations::UserLocationProcess.sync(user.id)
    end
  end
end
