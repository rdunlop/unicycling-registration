require 'spec_helper'

# The `.sortable` tables, which DataTables sorts and searches (legacy_application.js)
describe 'Sortable tables', :js do
  let(:user) { FactoryBot.create(:super_admin_user) }

  include_context 'basic event configuration'

  before { login_as user }

  # The text of one column, top to bottom
  def column(number, within: 'table.sortable')
    all("#{within} tbody tr td:nth-child(#{number})").map(&:text)
  end

  # Sorting happens just after the click, so wait for the new order
  def expect_column(number, values, within: 'table.sortable')
    expect(page).to have_css("#{within} tbody tr:first-child td:nth-child(#{number})", text: values.first, exact_text: true)
    expect(column(number, within: within)).to eq(values)
  end

  def sort_by(heading, within: 'table.sortable')
    find("#{within} thead th", text: heading, exact_text: true).click
  end

  describe 'on the styles page' do
    before do
      visit styles_path(locale: :en)
      wait_for_page_scripts
    end

    it 'sorts by text, up and down' do
      within('#sortable-tables') do
        expect_column 1, ['Banquet Ticket', 'Medal', 'T-Shirt']

        sort_by 'Item'
        expect_column 1, ['T-Shirt', 'Medal', 'Banquet Ticket']

        sort_by 'Item'
        expect_column 1, ['Banquet Ticket', 'Medal', 'T-Shirt']
      end
    end

    it 'sorts by number, up and down' do
      within('#sortable-tables') do
        sort_by 'Number sold'
        expect_column 2, %w[7 12 40]
        # only that column is marked as sorted, though the first one breaks ties
        expect(page).to have_css('th.dt-ordering-asc', count: 1, text: 'Number sold')

        sort_by 'Number sold'
        expect_column 2, %w[40 12 7]
      end
    end

    it 'offers a search box only on a searchable table' do
      expect(page).to have_css('#searchable-tables input[type="search"]')
      expect(page).to have_no_css('#sortable-tables input[type="search"]')
    end

    # Each column here sorted in this order with DataTables 1.10
    it 'sorts dates, times, money and accented names as it always has' do
      columns = {
        'Long date' => ['November 01, 2025 11:05', 'January 03, 2026 08:05', 'October 21, 2026 09:05'],
        'US date' => ['03/15/2024', '12/01/2025', '01/02/2026'],
        'Time' => ['0:59.999', '10:00.000', '1:02.345'],
        'Money' => ['$1,250.50 USD', '$12.00 USD', '$7.00 USD'],
        'Count' => ['9', '10', '1,000'],
        'Name' => %w[Eve Zimmer Émond]
      }

      columns.each do |heading, ascending|
        page.execute_script(<<~JS, heading, ascending.rotate)
          var table = document.createElement('table');
          table.id = 'made_up';
          table.innerHTML = '<thead><tr><th></th></tr></thead><tbody></tbody>';
          table.querySelector('th').textContent = arguments[0];
          arguments[1].forEach(function(value) { table.tBodies[0].insertRow().insertCell().textContent = value; });
          document.body.appendChild(table);
          new DataTable(table, { paging: false, info: false, searching: false, columnDefs: sortableColumnTypes(table) });
        JS

        expect_column 1, ascending, within: '#made_up'
        page.execute_script("document.querySelector('#made_up').closest('.dt-container').remove()")
      end
    end
  end

  it 'sorts and searches Manage All Registrants' do
    FactoryBot.create(:competitor, first_name: 'Zoe', last_name: 'Åberg')
    FactoryBot.create(:competitor, first_name: 'Adam', last_name: 'Zimmer')
    FactoryBot.create(:competitor, first_name: 'Chloe', last_name: 'Émond')

    visit manage_all_registrants_path(locale: :en)
    wait_for_page_scripts

    sort_by 'Last Name'
    expect_column 2, %w[Zimmer Åberg Émond]

    sort_by 'Last Name'
    expect_column 2, %w[Émond Åberg Zimmer]

    find('input[type="search"]').set('zim')
    expect(page).to have_css('table.sortable tbody tr', count: 1)
    expect_column 2, %w[Zimmer]

    # an accent has to be typed to match, as before
    find('input[type="search"]').set('Åberg')
    expect_column 2, %w[Åberg]

    find('input[type="search"]').set('nobody at all')
    expect(page).to have_css('table.sortable tbody', text: 'No matching records found')
  end

  it 'sorts a results table' do
    competition = FactoryBot.create(:timed_competition, :published, awarded: true, award_title_name: 'Zulu race')
    FactoryBot.create(:timed_competition, :published, awarded: true, award_title_name: 'Alpha race', event: competition.event)

    visit results_path(locale: :en)
    wait_for_page_scripts

    expect_column 1, ['Alpha race', 'Zulu race']
    sort_by 'Competition'
    expect_column 1, ['Zulu race', 'Alpha race']
  end

  it "sorts a payment summary's money, on a page with two tables" do
    expense_group = FactoryBot.create(:expense_group)
    items = { 'Cheap' => 7, 'Dear' => 100, 'Middle' => 12 }.map do |name, cost|
      FactoryBot.create(:expense_item, name: name, cost: cost, expense_group: expense_group)
    end
    payment = FactoryBot.create(:payment, :completed)
    items.each { |item| FactoryBot.create(:payment_detail, payment: payment, line_item: item, amount: item.cost) }
    FactoryBot.create(:coupon_code, name: 'Early bird')

    visit summary_payments_path(locale: :en)
    wait_for_page_scripts
    expect(page).to have_css('table.sortable.dataTable', count: 2)

    visit payment_summary_expense_group_path(expense_group, locale: :en)
    wait_for_page_scripts
    total = 'Total Amount Paid'
    number = all('table.sortable thead th').map(&:text).index(total) + 1

    sort_by total
    expect_column number, ['$100.00 USD', '$12.00 USD', '$7.00 USD'].sort
    sort_by total
    expect_column number, ['$100.00 USD', '$12.00 USD', '$7.00 USD'].sort.reverse
  end

  it 'leaves an empty table usable' do
    visit all_sent_emails_path(locale: :en)
    wait_for_page_scripts

    expect(page).to have_css('table.sortable.dataTable tbody', text: 'No data available in table')
    sort_by 'Subject'
    expect(page).to have_css('table.sortable tbody tr', count: 1)
  end
end
