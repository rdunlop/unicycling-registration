require 'spec_helper'

describe 'The Events step', :js do
  let(:user) { FactoryBot.create(:user) }
  let(:registrant) { FactoryBot.create(:competitor, user: user) }
  let(:event) { FactoryBot.create(:event, name: 'Trials') }
  let!(:categories) { FactoryBot.create_list(:event_category, 2, event: event) }
  let!(:team_name) { FactoryBot.create(:event_choice, event: event, cell_type: 'text', label: 'Team name') }
  let!(:own_cycle) { FactoryBot.create(:event_choice, event: event, label: 'Own unicycle') }

  # on the same tab as Trials
  let!(:high_jump) { FactoryBot.create(:event, name: 'High Jump', category: event.category) }

  include_context 'basic event configuration'

  before do
    login_as user
    visit registrant_build_path(registrant, :add_events, locale: :en)
    wait_for_page_scripts
  end

  it "clears an event's details when the event is unticked" do
    row = find('tr.event', text: 'Trials')
    other_row = find('tr.event', text: 'High Jump')
    other_row.find("input[type='checkbox']").check

    row.check 'Trials'
    row.find('select').select categories.last.name
    row.fill_in 'Team name', with: 'The Wheelers'
    row.check 'Own unicycle'

    row.uncheck 'Trials'

    expect(row.find('select').value).to be_blank
    expect(row).to have_field('Team name', with: '')
    expect(row).to have_unchecked_field('Own unicycle')
    expect(other_row).to have_checked_field('High Jump')

    click_button 'Save & Continue'

    expect(page).to have_current_path(%r{build/add_volunteers})
    expect(registrant.reload.registrant_event_sign_ups.select(&:signed_up).map { |sign_up| sign_up.event.name }).to eq(['High Jump'])
  end
end
