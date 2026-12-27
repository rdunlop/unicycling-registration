require 'spec_helper'

describe 'The total on the new payment page', :js do
  let(:user) { FactoryBot.create(:user) }

  include_context 'unpaid registration'
  include_context 'basic event configuration', test_mode: true
  include_context 'optional expense_item', cost: 7

  before do
    login_as user
    visit new_payment_path(locale: :en)
    wait_for_page_scripts
  end

  it 'adds up the selected items as they change' do
    expect(find('.js--total')).to have_text('27.00')

    first('input.delete_payment_item[data-cents="700.0"]').uncheck
    expect(find('.js--total')).to have_text('20.00')

    click_link 'Unselect All'
    expect(find('.js--total')).to have_text('0.00', exact: true)

    click_link 'Select All'
    expect(find('.js--total')).to have_text('27.00')
  end
end
