# The name of any convention, from whichever host asks
module ConventionNamesHelper
  def convention_name(tenant)
    Rails.cache.fetch(["sso/convention_name", tenant.id, I18n.locale], expires_in: 5.minutes) do
      name = Apartment::Tenant.switch(tenant.subdomain) do
        config = EventConfiguration.singleton
        config.long_name.presence || config.short_name.presence
      end
      name || tenant.description
    end
  end
end
