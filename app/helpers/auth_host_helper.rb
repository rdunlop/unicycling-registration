# The central login host, which every convention shares.
# It is switched off unless AUTH_SUBDOMAIN is set.
module AuthHostHelper
  # Like config.domain, this includes the port when the domain does
  def auth_host
    subdomain = Rails.configuration.auth_subdomain
    "#{subdomain}.#{Rails.configuration.domain}" if subdomain.present?
  end

  def auth_base_url
    "#{Rails.configuration.force_ssl ? 'https' : 'http'}://#{auth_host}"
  end
end
