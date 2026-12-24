# Creates a "smoke" convention and its two users in a local development database,
# so that the staging smoke test can be run locally. See smoke/README.md.
abort "Development only" unless Rails.env.development?

Tenant.find_or_create_by!(subdomain: "smoke") do |tenant|
  tenant.description = "Smoke test"
  tenant.admin_upgrade_code = SecureRandom.hex
end

# Start from an empty convention each time, with the current schema.
begin
  Apartment::Tenant.drop("smoke")
rescue Apartment::TenantNotFound
  nil # first run
end
Apartment::Tenant.create("smoke")

Apartment::Tenant.switch("smoke") do
  Rails.application.load_seed

  EventConfiguration.singleton.update!(
    short_name: "Smoke", long_name: "Smoke test convention", start_date: 6.months.from_now,
    event_sign_up_closed_date: 5.months.from_now, contact_email: "smoke@example.com",
    under_construction: false, test_mode: false
  )

  { "SMOKE_USER" => nil, "SMOKE_ADMIN" => :super_admin }.each do |prefix, role|
    user = User.find_or_initialize_by(email: ENV.fetch("#{prefix}_EMAIL"))
    user.password = ENV.fetch("#{prefix}_PASSWORD")
    user.confirmed_at ||= Time.current
    user.save!
    user.add_role(role) if role
    UserConvention.find_or_create_by!(user: user, subdomain: "smoke")
  end
end
puts "Ready: http://smoke.localhost:3000"
