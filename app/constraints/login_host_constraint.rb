# Routes inside this constraint only answer on the login host
class LoginHostConstraint
  include AuthHostHelper

  def matches?(request)
    return false if auth_host.blank?

    request.host.casecmp?(auth_host.split(":").first)
  end
end
