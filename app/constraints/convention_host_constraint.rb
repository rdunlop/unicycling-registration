# Routes inside this constraint only exist while there is a login host,
# and do not answer on it
class ConventionHostConstraint
  include AuthHostHelper

  def matches?(request)
    auth_host.present? && !LoginHostConstraint.new.matches?(request)
  end
end
