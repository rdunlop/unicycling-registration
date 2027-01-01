# The conventions which the signed-in user has joined, for the header of a convention's pages
module MyConventionsHelper
  def my_conventions_menu_items
    Tenant.joined_by(current_user).map do |tenant|
      {
        name: convention_short_name(tenant),
        # Through the convention's sign-in, so that they arrive signed in
        url: convention_entry_url(tenant),
        current: tenant.subdomain == Apartment::Tenant.current
      }
    end
  end

  def convention_entry_url(tenant)
    "#{tenant.base_url}#{sso_start_path(return_path: '/')}"
  end
end
