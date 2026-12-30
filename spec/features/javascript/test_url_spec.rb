require 'spec_helper'

describe 'The "Test this URL" link', :js do
  let(:user) { FactoryBot.create(:super_admin_user) }
  # any page of the app will do, as long as it isn't the one with the link
  let(:address) { popup_styles_path }

  include_context 'basic event configuration'

  before { login_as user }

  shared_examples 'a link to the typed address' do |field|
    it 'opens the typed address on the first click' do
      wait_for_controller('popup')
      fill_in field, with: address
      click_link 'Test this URL'

      expect(page).to have_css("dialog.popup[open] iframe[src$='#{address}']")
    end

    it 'opens nothing while the box is empty' do
      wait_for_controller('popup')
      fill_in field, with: ''
      click_link 'Test this URL'

      expect(page).not_to have_css('dialog')
    end

    it 'does not run a javascript: address' do
      wait_for_controller('popup')
      fill_in field, with: 'javascript:parent.document.title="it ran"'
      click_link 'Test this URL'

      expect(page).not_to have_css('dialog')
      expect(page.title).not_to eq('it ran')
    end
  end

  describe 'on a category' do
    before { visit edit_convention_setup_category_path(FactoryBot.create(:category), locale: :en) }

    it_behaves_like 'a link to the typed address', 'category_info_url'
  end

  describe 'on an expense group' do
    before { visit edit_expense_group_path(FactoryBot.create(:expense_group), locale: :en) }

    it_behaves_like 'a link to the typed address', 'expense_group_info_url'
  end

  describe 'on the registrant types page' do
    before { visit registrant_types_event_configuration_path(locale: :en) }

    it_behaves_like 'a link to the typed address', 'event_configuration_comp_noncomp_url'
  end
end
