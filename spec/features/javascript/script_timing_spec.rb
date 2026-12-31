require 'spec_helper'

# Serves legacy_application.js late, and has it record what it found on arrival
class LateLegacyScript
  def initialize(app)
    @app = app
  end

  def call(env)
    return @app.call(env) unless env['PATH_INFO'].include?('legacy_application')

    sleep 1
    status, headers, body = @app.call(env.except('HTTP_ACCEPT_ENCODING', 'HTTP_IF_NONE_MATCH', 'HTTP_IF_MODIFIED_SINCE'))
    script = +"window.jqueryWasReady = jQuery.isReady;\n"
    body.each { |part| script << part.b }
    body.close if body.respond_to?(:close)

    [status, headers.merge('content-length' => script.bytesize.to_s), [script]]
  end
end

# legacy_application.js is deferred, and runs after application.js has loaded jQuery.
# If it arrives late, jQuery is already ready, and each `$(function() {...})` in it
# runs at once, before the code further down has been run.
describe 'legacy_application.js, when jQuery is ready before it runs', :js do
  let(:user) { FactoryBot.create(:user) }

  include_context 'basic event configuration'

  before do
    Capybara.app = LateLegacyScript.new(Capybara.app)
    # an earlier spec may have left the script in the browser's cache
    page.driver.browser.network.cache = false
    login_as user
    visit styles_path(locale: :en)
    wait_for_page_scripts
  end

  # This app has a server and a browser of its own, so close the browser
  after do
    page.reset! # raises any error from the server, which `quit` would discard
    page.quit
  end

  it 'runs all of the script' do
    expect(page.evaluate_script('window.jqueryWasReady')).to be(true)
    # set at the end of the file
    expect(page.evaluate_script('typeof window.set_sortable')).to eq('function')

    within('#show-on-select') do
      select 'Longest Time', from: 'styles_scoring_class'
      expect(page).to have_no_text('Shown for Timed Multi-Lap.')
    end
  end
end
