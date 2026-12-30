require 'spec_helper'

# The test environment has caching off, so turn it on here, with a real store,
# and check that nothing on the registrant page is left over from an earlier view.
describe "Registrant page with caching on", :caching do
  include Devise::Test::IntegrationHelpers

  around do |example|
    store = ActionController::Base.cache_store
    ActionController::Base.cache_store = ActiveSupport::Cache::MemoryStore.new
    example.run
    ActionController::Base.cache_store = store
  end

  let(:user) { FactoryBot.create(:user) }
  let(:event_planner) { FactoryBot.create(:event_planner) }
  let!(:config) { FactoryBot.create(:event_configuration, :with_waiver_pdf) }
  let(:registrant) { FactoryBot.create(:competitor, user: user) }

  def view_page(viewer = user)
    # Sign in only when the viewer changes: signing in updates the user, which would
    # change their cache key, and a real visitor stays signed in between views.
    sign_in(@signed_in = viewer) unless @signed_in == viewer
    get registrant_path(registrant.bib_number, locale: :en)
    expect(response).to be_successful
    Capybara.string(response.body)
  end

  it "follows the waiver setting" do
    expect(view_page).to have_css(".print_waiver_link")

    config.update!(waiver: "online")
    expect(view_page).to have_no_css(".print_waiver_link")

    config.update!(waiver: "print")
    expect(view_page).to have_css(".print_waiver_link")

    config.update!(waiver: "none")
    expect(view_page).to have_no_css(".print_waiver_link")
  end

  it "links Done to the current user's own registrants" do
    expect(view_page).to have_link("Done", href: "/en/users/#{user.id}/registrants")
    expect(view_page(event_planner)).to have_link("Done", href: "/en/users/#{event_planner.id}/registrants")
  end

  it "shows edit controls according to the current settings" do
    FactoryBot.create(:expense_item)
    element = ".js--showElement[data-key='create_rei']"
    expect(view_page).to have_css(element, visible: :all)

    config.update!(add_expenses_end_date: Date.yesterday)
    expect(view_page).to have_no_css(element, visible: :all)
  end

  it "follows the volunteer setting" do
    config.update!(volunteer_option: "generic")
    expect(view_page).to have_css(".registrant_details_summary", text: "Volunteer")

    config.update!(volunteer_option: "none")
    expect(view_page).to have_no_css(".registrant_details_summary", text: "Volunteer")
  end

  it "follows the settings behind the unpaid warnings" do
    allow_any_instance_of(Registrant).to receive(:unpaid_warnings) do |_registrant, current_config|
      current_config.volunteer? ? ["Volunteer warning"] : []
    end
    config.update!(volunteer_option: "generic")
    expect(view_page).to have_css(".unpaid_warning", text: "Volunteer warning")

    config.update!(volunteer_option: "none")
    expect(view_page).to have_no_css(".unpaid_warning")
  end

  it "offers the song instructions only to people who may add songs" do
    config.update!(music_submission_end_date: Date.yesterday)
    FactoryBot.create(:song, registrant: registrant, user: user)
    href = "/en/registrants/#{registrant.to_param}/songs"
    admin = FactoryBot.create(:super_admin_user)
    allow_any_instance_of(Registrant).to receive(:events_with_music_allowed).and_return([:event])

    view_page(admin) # the first request of the day saves the config, which changes the cache keys
    expect(view_page(admin)).to have_css(".edit_link_block a[href='#{href}']")
    expect(view_page).to have_no_css(".edit_link_block a[href='#{href}']")
  end
end
