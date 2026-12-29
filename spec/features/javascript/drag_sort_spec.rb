require 'spec_helper'

describe 'Drag sorting heat lane assignments', :js do
  let(:user) { FactoryBot.create(:super_admin_user) }
  let(:age_group_entry) { FactoryBot.create(:age_group_entry) }
  let(:competition) { FactoryBot.create(:timed_competition, age_group_type: age_group_entry.age_group_type) }
  let!(:assignments) do
    [1, 2, 3].map do |lane|
      competitor = FactoryBot.create(:event_competitor, competition: competition)
      competitor.update_column(:age_group_entry_id, age_group_entry.id)
      FactoryBot.create(:lane_assignment, competition: competition, competitor: competitor, heat: 1, lane: lane)
    end
  end

  include_context 'basic event configuration'

  before do
    login_as user
    visit set_sort_competition_heats_path(competition, age_group_entry.to_age_group_param, locale: :en)
    wait_for_page_scripts
  end

  def row(assignment)
    find("tr#age_group_entry_#{assignment.id}")
  end

  # Drop near the bottom edge of the target row. A row dragged down lands after
  # the target, and a row dragged up lands where the row below the target was.
  def drag(assignment, onto:)
    target = row(onto)
    y = target.evaluate_script('this.offsetHeight') - 2
    row(assignment).find('td.handle').drag_to(target, x: 10, y: y, offset: :top)
  end

  # The rows of the table, in order, each with its lane number
  def expect_rows(*rows)
    rows.each.with_index(1) do |(assignment, lane), position|
      expect(page).to have_css(
        "tbody.drag_drop_sortable tr:nth-child(#{position})#age_group_entry_#{assignment.id} td:nth-child(3)",
        exact_text: lane.to_s
      )
    end
  end

  # What a reload of the page shows
  def expect_saved_rows(*rows)
    expect_rows(*rows)
    expect(rows.map { |assignment, _| assignment.reload.lane }).to eq(rows.map(&:last))

    visit current_path
    expect_rows(*rows)
  end

  describe 'without "move_lane", which keeps the lane numbers in place' do
    it 'saves a row moved down' do
      first, second, third = assignments
      drag first, onto: second

      expect_saved_rows([second, 1], [first, 2], [third, 3])
    end

    it 'saves a row moved up' do
      first, second, third = assignments
      drag third, onto: first

      expect_saved_rows([first, 1], [third, 2], [second, 3])
    end

    it 'saves a row moved to the end' do
      first, second, third = assignments
      drag first, onto: third

      expect_saved_rows([second, 1], [third, 2], [first, 3])
    end
  end

  describe 'with "move_lane", which gives the moved row a new lane number' do
    before { check 'move_lane' }

    it 'saves a row moved down' do
      first, second, third = assignments
      drag first, onto: second

      expect_saved_rows([second, 2], [first, 3], [third, 4])
    end

    it 'saves a row moved up' do
      first, second, third = assignments
      drag third, onto: first

      expect_saved_rows([first, 1], [third, 2], [second, 3])
    end

    it 'saves a row moved to the end' do
      first, second, third = assignments
      drag first, onto: third

      expect_saved_rows([second, 2], [third, 3], [first, 4])
    end
  end

  it 'says so, and puts the row back, when the order cannot be saved' do
    first, second, third = assignments
    third.destroy # someone else removed it after this page was loaded
    drag first, onto: second

    expect(page).to have_css('.sortable_error', text: 'The new order was not saved')
    expect(page).to have_css("tbody.drag_drop_sortable tr:first-child#age_group_entry_#{first.id}")
    expect([first.reload.lane, second.reload.lane]).to eq([1, 2])
  end
end
