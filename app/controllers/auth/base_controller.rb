# The base class for pages on the central login host.
# They belong to no convention, so they use the public schema and need no tenant.
module Auth
  class BaseController < ApplicationController
    layout "global"

    # The elevator already picks "public", unless a tenant or alias claims the host
    prepend_around_action :use_public_schema
    skip_before_action :load_tenant
    before_action :skip_authorization

    helper_method :current_config_available_locales

    private

    def use_public_schema(&block)
      Apartment::Tenant.switch("public", &block)
    end

    # Any convention may send its users here, so offer every language,
    # not only those which the public schema's configuration enables.
    def current_config_available_locales
      EventConfiguration.all_available_languages
    end

    # Without a tenant, an unset TRANSLATIONS_SUBDOMAIN would otherwise match
    def translation_domain?
      false
    end
  end
end
