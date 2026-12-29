require 'spec_helper'

describe 'Editing a registration after a required event choice is added' do
  let(:user) { FactoryBot.create :user }
  let(:event) { Event.first }
  let(:registrant) { FactoryBot.create(:competitor, user: user) }

  include_context 'basic event configuration'
  include_context 'user is logged in'

  before do
    FactoryBot.create(:registrant_event_sign_up, registrant: registrant, event: event, event_category: event.event_categories.first)
    # The organizer adds a required choice after the registrant has signed up
    FactoryBot.create(:event_choice, event: event, cell_type: "text", label: "Shirt Size")

    visit user_registrants_path(user)
    click_link 'Edit', class: 'competitor_button'
  end

  it "saves the name step, and marks the registration as incomplete" do
    fill_in 'registrant_first_name', with: 'Newname'
    click_button 'Save & Continue'

    expect(page).to have_current_path(%r{build/add_events})
    expect(registrant.reload.first_name).to eq('Newname')
    expect(registrant).not_to be_validated

    visit user_registrants_path(user)
    expect(page).to have_css('span.incomplete')
  end

  it "can go through the whole wizard, supplying the missing choice on the events step" do
    click_button 'Save & Continue' # name

    click_button 'Save & Continue' # events, without the choice
    expect(page).to have_current_path(%r{build/add_events})
    expect(page).to have_content('Shirt Size must be specified')
    expect(registrant.reload).not_to be_validated

    fill_in 'Shirt Size', with: 'Large'
    click_button 'Save & Continue' # events
    expect(page).to have_current_path(%r{build/add_volunteers})

    click_button 'Save & Continue' # volunteers
    expect(page).to have_current_path(%r{build/add_contact_details})
    click_button 'Save & Continue' # contact details
    expect(page).to have_current_path(%r{build/expenses})
    click_button 'Save & Continue' # expenses

    expect(page).to have_current_path(registrant_path(registrant))
    expect(registrant.reload).to be_validated
  end
end
