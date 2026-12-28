module CopyableRegistrantTypes
  private

  # The registrant types which can be chosen when copying people. Spectator is
  # only offered to somebody who is creating a spectator.
  def copyable_registrant_types(user, requested_type)
    types = %w[competitor noncompetitor]
    types << "spectator" if requested_type == "spectator"

    types.select { |type| policy(Registrant.new(user: user, registrant_type: type)).create? }
  end
end
