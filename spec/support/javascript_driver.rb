# Specs tagged `js: true` run in headless Chrome, through Cuprite (no chromedriver).
# Chrome is found on the PATH; set BROWSER_PATH to use another binary.
require 'capybara/cuprite'

Capybara.register_driver(:cuprite) do |app|
  Capybara::Cuprite::Driver.new(
    app,
    window_size: [1400, 1000],
    js_errors: true, # an uncaught JavaScript error fails the spec
    process_timeout: 30,
    timeout: 120, # the first request compiles the assets, which is slow
    # Only talk to the test server, so that no spec depends on a third-party site
    url_allowlist: [%r{\Ahttps?://127\.0\.0\.1[:/]}],
    # Chrome's sandbox does not work as root in a container
    browser_options: { 'no-sandbox' => nil }
  )
end
Capybara.javascript_driver = :cuprite

# Browser specs are served by a separate thread. The tenant elevator is off in
# the test environment, so select the test tenant for every request there.
class TestTenantMiddleware
  def initialize(app)
    @app = app
  end

  def call(env)
    Apartment::Tenant.switch!('testing')
    @app.call(env)
  end
end

# Capybara keeps a server and a browser for each app object, and closes neither before
# the end of the run. So all the browser specs use this one object, and share one of each.
# Capybara resets the session after each example, and Cuprite then discards the browser
# context: the pages, cookies, local storage and cache. It also restores the window size.
# A spec which sets another app must quit its session (see script_timing_spec.rb).
BROWSER_SPECS_APP = TestTenantMiddleware.new(Rails.application)

RSpec.configure do |config|
  config.before(:each, :js, type: :feature) do
    Capybara.app = BROWSER_SPECS_APP
  end

  config.around(:each, :js) do |example|
    app = Capybara.app
    example.run
  ensure
    Capybara.app = app
  end
end
