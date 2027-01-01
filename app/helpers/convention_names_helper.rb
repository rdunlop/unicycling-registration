# The name of any convention, from whichever host asks
module ConventionNamesHelper
  def convention_name(tenant)
    cached_convention_name(tenant, "convention_name") { |config| config.long_name.presence || config.short_name.presence }
  end

  # For places with little room, such as the header menu
  def convention_short_name(tenant)
    cached_convention_name(tenant, "convention_short_name") { |config| config.short_name.presence || config.long_name.presence }
  end

  private

  def cached_convention_name(tenant, key)
    Rails.cache.fetch(["sso/#{key}", tenant.id, I18n.locale], expires_in: 5.minutes) do
      name = Apartment::Tenant.switch(tenant.subdomain) { yield EventConfiguration.singleton }
      name || tenant.description
    end
  end
end
