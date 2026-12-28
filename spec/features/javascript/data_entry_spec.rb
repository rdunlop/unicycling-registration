require 'spec_helper'

describe 'The two-attempt data entry form', :js do
  let(:user) { FactoryBot.create(:super_admin_user) }
  let(:competition) { FactoryBot.create(:timed_competition) }

  include_context 'basic event configuration'

  before do
    FactoryBot.create(:event_competitor, competition: competition, bib_number: 101)
    login_as user
    visit user_competition_two_attempt_entries_path(user, competition, is_start_times: false, locale: :en)
    wait_for_page_scripts
  end

  def enter_attempts(minutes:, seconds:)
    fill_in 'two_attempt_entry[first_attempt][minutes]', with: minutes
    fill_in 'two_attempt_entry[first_attempt][seconds]', with: seconds
    fill_in 'two_attempt_entry[first_attempt][thousands]', with: '0'
    fill_in 'two_attempt_entry[second_attempt][minutes]', with: minutes
    fill_in 'two_attempt_entry[second_attempt][seconds]', with: seconds
    fill_in 'two_attempt_entry[second_attempt][thousands]', with: '0'
    click_button 'Submit'
  end

  it 'adds a row without reloading the page, ready for the next entry' do
    page.execute_script('window.notReloaded = true')
    find('select#two_attempt_entry_bib_number + .select2-container .select2-selection').click
    find('.select2-container--open .select2-results__option', text: '101').click

    enter_attempts(minutes: '1', seconds: '23')

    expect(page).to have_css('table.two_attempt_entries tbody tr td', text: '101', exact_text: true)
    # the form is reset, and the competitor box is opened again
    expect(page).to have_field('two_attempt_entry[first_attempt][minutes]', with: '')
    expect(page).to have_css('.select2-container--open')
    expect(page.evaluate_script('window.notReloaded')).to be(true)
    expect(TwoAttemptEntry.where(competition: competition).pluck(:bib_number)).to eq([101])
  end

  it 'shows the errors on the form' do
    # no competitor selected
    enter_attempts(minutes: '1', seconds: '23')

    expect(page).to have_css('#error_explanation', text: 'Bib number')
    expect(TwoAttemptEntry.count).to eq(0)
  end
end
