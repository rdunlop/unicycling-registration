require 'spec_helper'

describe 'The registration wizard', :js do
  let(:user) { FactoryBot.create(:user) }

  include_context 'basic event configuration'

  before do
    login_as user
    visit user_registrants_path(user, locale: :en)
    click_link 'Create New Competitor'
    wait_for_page_scripts
  end

  it 'selects the competitive gender to match the pronouns' do
    choose 'He/him'

    expect(page).to have_checked_field('Male')
  end

  it 'asks for other pronouns only when "Other" is chosen' do
    expect(page).not_to have_field('registrant_other_pronoun')

    choose 'registrant_pronouns_other_please_specify'

    expect(page).to have_field('registrant_other_pronoun')
  end

  it 'registers a competitor from name to expenses' do
    fill_in 'registrant_first_name', with: 'Robin'
    fill_in 'registrant_last_name', with: 'Dunlop'
    select 'May', from: 'registrant_birthday_2i'
    select '20', from: 'registrant_birthday_3i'
    select '1982', from: 'registrant_birthday_1i'
    choose 'He/him'
    click_button 'Save & Continue'

    check '100m'
    click_button 'Save & Continue'

    expect(page).to have_current_path(%r{build/add_volunteers})
    click_button 'Save & Continue'

    expect(page).to have_current_path(%r{build/add_contact_details})
    wait_for_page_scripts
    fill_in 'Email', with: 'email@example.com'
    fill_in 'Address', with: '123 Fake street'
    fill_in 'City', with: 'Springfield'
    select2 'United States', from: 'registrant_contact_detail_attributes_country_residence', search: 'United States'
    # the states of the chosen country are fetched, and get their own select2 box
    select2 'Illinois', from: 'registrant_contact_detail_attributes_state_code', search: 'Illi'
    fill_in 'Zip', with: '123456'
    fill_in 'registrant_contact_detail_attributes_emergency_name', with: 'John Smith'
    fill_in 'registrant_contact_detail_attributes_emergency_relationship', with: 'friend'
    fill_in 'registrant_contact_detail_attributes_emergency_primary_phone', with: '123-123-1234'
    click_button 'Save & Continue'

    expect(page).to have_current_path(%r{build/expenses})
    contact_detail = user.registrants.reload.first.contact_detail
    expect(contact_detail.country_residence).to eq('US')
    expect(contact_detail.state_code).to eq('IL')
  end
end
