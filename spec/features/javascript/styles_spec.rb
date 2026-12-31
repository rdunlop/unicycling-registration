require 'spec_helper'

# /styles shows most of the interactive elements on one page
describe 'The styles page', :js do
  let(:user) { FactoryBot.create(:user) }

  include_context 'basic event configuration'

  before do
    login_as user
    visit styles_path(locale: :en)
    wait_for_page_scripts
  end

  # A JavaScript error fails any of these, through the driver's `js_errors`
  it 'loads all of its scripts and styles' do
    failed = page.driver.browser.network.traffic.select { |exchange| exchange.response && exchange.response.status >= 400 }

    expect(failed.map(&:url)).to be_empty
  end

  it 'turns every select box into a working select2 box' do
    expect(page).to have_css('select.chosen-select.select2-hidden-accessible', minimum: 3, visible: :all)
    expect(page).to have_css('select.chosen-select + .select2-container', count: all('select.chosen-select', visible: :all).size)

    select2 'Option 3', from: 'the_select'

    expect(find('#the_select', visible: :all).value).to eq('Option 3')
  end

  it 'asks before leaving a convention, on My conventions' do
    within('#my-conventions') do
      dismiss_confirm { click_button 'Leave this convention' }
      expect(page).to have_css('.convention_list__leave')

      accept_confirm('Are you sure you want to leave NAUCC 2027?') { click_button 'Leave this convention' }
    end

    expect(page).to have_content('Example only: nothing was saved.')
  end

  it "uses the browser's own date fields" do
    expect(page).to have_field('end_date', type: 'date', with: '2015-05-20')
    expect(page).to have_field('end_datetime', type: 'datetime-local', with: '2015-05-20T11:30')

    within('#date-pickers') do
      expect(page).to have_field('styles_date', type: 'date', with: '2015-05-20')
      expect(page).to have_field('styles_date_time', type: 'datetime-local', with: '2015-05-20T11:30')
      expect(page).to have_field('styles_blank_date', type: 'date', with: '')
    end
  end

  it 'knows the first and last allowed day of a limited date field' do
    field = find('#styles_limited_date[min="2015-05-10"][max="2015-05-25"]')

    field.set('2015-05-26')
    expect(field.evaluate_script('this.validity.rangeOverflow')).to be(true)
    field.set('2015-05-09')
    expect(field.evaluate_script('this.validity.rangeUnderflow')).to be(true)
    field.set('2015-05-25')
    expect(field.evaluate_script('this.validity.valid')).to be(true)
  end

  it 'gives an added date row the next day' do
    within('#nested-dates') do
      click_link 'add new date'

      expect(all("input[type='date']").map(&:value)).to eq(%w[2015-05-20 2015-05-21])
    end
  end

  it 'shows what a failed drag to re-order looks like' do
    check 'fail_save'
    first_row = find('tr#styles_entry_1')
    last_row = find('tr#styles_entry_3')
    first_row.drag_to(last_row, x: 10, y: last_row.evaluate_script('this.offsetHeight') - 2, offset: :top)

    expect(page).to have_css('.sortable_error', text: 'The new order was not saved. This is an example of a failed save.')
    expect(page).to have_css('tr:first-child#styles_entry_1')
  end

  it 'shows the blocks which match the select box' do
    longest_or_shortest = 'Shown for Shortest Time and Longest Time.'
    multi_lap = 'Shown for Timed Multi-Lap.'

    within('#show-on-select') do
      expect(page).to have_text(longest_or_shortest)
      expect(page).to have_text(multi_lap)

      select 'Longest Time', from: 'styles_scoring_class'
      expect(page).to have_text(longest_or_shortest)
      expect(page).to have_no_text(multi_lap)

      select 'Timed Multi-Lap', from: 'styles_scoring_class'
      expect(page).to have_text(multi_lap)
      expect(page).to have_no_text(longest_or_shortest)

      select '', from: 'styles_scoring_class'
      expect(page).to have_text(longest_or_shortest)
      expect(page).to have_text(multi_lap)
    end
  end
end
