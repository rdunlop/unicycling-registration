require 'spec_helper'

describe 'A pop-up window', :js do
  let(:user) { FactoryBot.create(:user) }

  include_context 'basic event configuration'

  before { login_as user }

  describe 'opened from a link' do
    before do
      visit styles_path(locale: :en)
      wait_for_controller('popup')
      click_link "What's the difference?"
    end

    it "shows the link's page" do
      expect(page).to have_css("dialog.popup[open] iframe[src$='#{popup_styles_path}']")
      within_frame(find('dialog.popup iframe')) do
        expect(page).to have_text('Pop-up contents')
      end
    end

    it 'closes with its button' do
      find('dialog.popup button[aria-label="Close"]').click

      expect(page).not_to have_css('dialog')
    end

    it 'closes with Escape' do
      expect(page).to have_css('dialog.popup[open]')
      page.driver.browser.keyboard.type(:Escape)

      expect(page).not_to have_css('dialog')
    end

    it 'closes with Escape from inside the page it shows' do
      within_frame(find('dialog.popup iframe')) do
        find('h2', text: 'Pop-up contents').click
      end
      page.driver.browser.keyboard.type(:Escape)

      expect(page).not_to have_css('dialog')
    end

    it 'closes with a click outside it' do
      expect(page).to have_css('dialog.popup[open]')
      page.driver.browser.mouse.click(x: 5, y: 5)

      expect(page).not_to have_css('dialog')
    end

    it 'stays open with a click inside it' do
      box = find('dialog.popup').evaluate_script('this.getBoundingClientRect().toJSON()')
      page.driver.browser.mouse.click(x: box['left'] + 5, y: box['top'] + 5)

      expect(page).to have_css('dialog.popup[open]')
    end
  end

  describe 'for the wheel sizes' do
    let(:registrant) { FactoryBot.create(:competitor, :minor, user: user, birthday: 8.years.ago) }
    let!(:event) { FactoryBot.create(:event, name: 'Trials', accepts_wheel_size_override: true) }

    before do
      visit registrant_build_path(registrant, :set_wheel_sizes, locale: :en)
      wait_for_controller('popup')
    end

    it 'sets a wheel size, removes it, and returns to the step' do
      click_link 'Set Other Wheel Sizes'

      within_frame(find('dialog.popup iframe')) do
        wait_for_page_scripts
        select2 'Trials', from: 'competition_wheel_size_event_id'
        select '20" Wheel', from: 'competition_wheel_size_wheel_size_id'
        click_button 'Set Wheel Size'

        expect(page).to have_text('successfully created.')
        expect(page).to have_css('tbody tr', text: 'Trials')
      end
      expect(registrant.competition_wheel_sizes.reload.map(&:event)).to eq([event])

      within_frame(find('dialog.popup iframe')) do
        wait_for_page_scripts
        accept_confirm { click_link 'Delete' }

        expect(page).to have_text('Override was successfully deleted.')
      end

      find('dialog.popup button[aria-label="Close"]').click

      expect(page).not_to have_css('dialog')
      click_button 'Save & Continue'
      expect(page).to have_current_path(%r{build/add_volunteers})
    end
  end
end
