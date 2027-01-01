require 'spec_helper'

# jQuery, Foundation, SortableJS and DataTables, pinned in config/importmap.rb
describe 'The shared JavaScript libraries', :js do
  let(:user) { FactoryBot.create(:super_admin_user) }

  include_context 'basic event configuration'

  before do
    login_as user
    visit styles_path(locale: :en)
    wait_for_page_scripts
  end

  def loaded_scripts
    page.driver.browser.network.traffic.filter_map { |exchange| exchange.request&.url }.grep(/\.js\z/)
  end

  it 'are the pinned versions' do
    expect(page).to have_css('#jquery_version', text: '3.7.1', exact_text: true)
    expect(page).to have_css('#foundation_version', text: '6.6.2', exact_text: true)
    expect(page).to have_css('#sortable_version', text: '1.15.6', exact_text: true)
    expect(page).to have_css('#datatables_version', text: '3.1.8', exact_text: true)
  end

  it 'are each loaded once, from vendor/javascript' do
    expect(loaded_scripts.grep(/jquery-\d/).size).to eq(1)
    expect(loaded_scripts.grep(/foundation-sites/).size).to eq(1)
    expect(loaded_scripts.grep(/sortablejs/).size).to eq(1)
    expect(loaded_scripts.grep(/datatables\.net-\d/).size).to eq(1)
    expect(loaded_scripts.grep(/datatables\.net-zf-\d/).size).to eq(1)
    # the copies in the gems
    expect(loaded_scripts.grep(%r{/(jquery|foundation)(\.self)?(-\h{20,})?\.js\z})).to be_empty

    legacy = Rails.application.assets['legacy_application.js'].to_s
    expect(legacy).not_to include('jQuery JavaScript Library', 'Sortable 1.')
  end

  it 'open a tab' do
    within('#tab-panels') do
      expect(page).to have_text('All events.')
      expect(page).not_to have_text('Track events.')

      click_link 'Track'

      expect(page).to have_text('Track events.')
      expect(page).not_to have_text('All events.')
    end
  end

  it 'show a tooltip' do
    find('#tooltips .label', text: 'Paid for').hover

    expect(page).to have_css('.tooltip', text: "This was already paid for, and can't be removed")
  end

  it 'open a drop-down menu' do
    within('#menus') do
      expect(page).not_to have_link('Freestyle')

      find('.menu a', text: 'Results', exact_text: true).hover

      expect(page).to have_link('Freestyle')
    end
  end

  it 'put each convention of the My conventions menu on its own row' do
    menu = find('#my-conventions .conventions_menu')
    menu.find('summary').click

    expect(menu).to have_link('Manage my conventions')
    boxes = menu.all('.conventions_menu__item').map { |item| item.evaluate_script('(({ top, left, width }) => [top, left, width])(this.getBoundingClientRect())') }
    tops, lefts, widths = boxes.transpose

    expect(tops.uniq.size).to eq(12)
    expect(lefts.uniq.size).to eq(1)
    expect(widths.uniq.size).to eq(1)
  end

  it 'open the navigation bar menu on a small screen' do
    page.current_window.resize_to(500, 900)
    bar = find('.title-bar[data-responsive-toggle="admin-bar-menu"]')
    expect(page).not_to have_css('#admin-bar-menu')

    bar.find('button.menu-icon').click

    expect(page).to have_css('#admin-bar-menu')
  end

  it 'drag rows into a new order' do
    within('#drag-rows') do
      find('tr.item', text: 'First category').drag_to(find('tr.item', text: 'Third category'))

      expect(page).to have_css('tbody tr:first-child', text: 'Second category')
      expect(page).not_to have_css('tbody tr:first-child', text: 'First category')
    end
  end

  it 'drag heat lanes into a new order' do
    within('#drag-heats') do
      find('tr', text: 'Scott').drag_to(find('tr', text: 'Jim'))

      expect(page).to have_css('tbody tr:first-child', text: 'Robin')
    end
  end
end
