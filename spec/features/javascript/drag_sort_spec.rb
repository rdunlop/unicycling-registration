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

  def lanes
    assignments.map { |assignment| assignment.reload.lane }
  end

  def row(assignment)
    find("tr#age_group_entry_#{assignment.id}")
  end

  # The server only handles some moves. It swaps lanes one row at a time, which
  # the unique index on (competition, heat, lane) rejects, and "move_lane" gives
  # the dragged row the next lane number, which has to be free. So this drags a
  # row to the bottom, with "move_lane" checked.
  it 'saves the new lane when a row is dragged to the bottom' do
    first, second, third = assignments
    check 'move_lane'

    # drop near the bottom edge of the last row, so that it lands after that row
    last_row = row(third)
    row(first).find('td.handle').drag_to(last_row, x: 10, y: last_row.evaluate_script('this.offsetHeight') - 2)

    # the server's response redraws the rows, with the new lane number
    expect(page).to have_css("tbody.drag_drop_sortable tr:nth-child(3)#age_group_entry_#{first.id} td:nth-child(3)", text: '4')
    expect(page).to have_css("tbody.drag_drop_sortable tr:first-child#age_group_entry_#{second.id}")
    expect(lanes).to eq([4, 2, 3])
    expect(third.reload.heat).to eq(1)
  end
end
