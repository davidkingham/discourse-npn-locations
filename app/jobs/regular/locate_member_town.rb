# frozen_string_literal: true

module Jobs
  # Adds the point on the map to a town that a member saved. It runs again later
  # when the map service doesn't answer, so saving never has to wait for it.
  class LocateMemberTown < ::Jobs::Base
    sidekiq_options retry: 10

    def execute(args)
      user = User.find_by(id: args[:user_id])
      ::Locations::UserLocationProcess.locate(user) if user
    end
  end
end
