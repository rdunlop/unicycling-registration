# Devise's emails, while there is a login host, link to it and not to a convention
module LoginHostMailerUrls
  include AuthHostHelper

  def default_url_options(options = {})
    return super unless params && params[:login_host]

    url_options = { host: auth_base_url, locale: I18n.locale }
    url_options[:convention] = Sso::ConventionParam.sign(params[:convention_id]) if params[:convention_id]
    url_options
  end
end
