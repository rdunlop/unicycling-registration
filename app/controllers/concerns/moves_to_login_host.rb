# For the Devise pages of a convention which now live on the login host.
# Emails sent before it was switched on still link to the convention.
module MovesToLoginHost
  extend ActiveSupport::Concern

  private

  def redirect_to_login_host(path)
    redirect_to "#{auth_base_url}#{path}", allow_other_host: true
  end

  # So that the login host knows where to send the visitor back to
  def convention_param
    Sso::ConventionParam.sign(@tenant.id)
  end
end
