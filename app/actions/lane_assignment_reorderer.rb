# Saves the new order of lane assignments, after a row was dragged on the page.
#
# Rows are listed in (heat, lane) order, so saving an order means choosing heats
# and lanes which sort that way:
#  - by default the rows are given the existing heats and lanes, in their new order
#  - with `move_lane`, only the moved row gets a new heat and lane, and the rows
#    after it in that heat are shifted up as far as needed to make room
class LaneAssignmentReorderer
  attr_reader :lane_assignments, :error

  # ids - the ids of the lane assignments, in their new order
  def initialize(competition, ids, move_lane: false, moved_id: nil)
    @competition = competition
    @ids = Array(ids).map(&:to_i)
    @move_lane = move_lane
    @moved_id = moved_id.to_i
  end

  def perform
    found = @competition.lane_assignments.where(id: @ids).index_by(&:id)
    @lane_assignments = found.values_at(*@ids)

    if @ids.uniq != @ids || @lane_assignments.any?(&:nil?)
      return fail_with("The list of lane assignments has changed.")
    end
    if @move_lane && @ids.exclude?(@moved_id)
      return fail_with("The moved row is unknown.")
    end

    save(@move_lane ? positions_moving_one_row : positions_in_new_order)
    true
  rescue ActiveRecord::RecordNotUnique
    fail_with("A heat and lane which it needs is already taken.")
  end

  private

  def fail_with(message)
    @error = message
    false
  end

  # the heats and lanes which these rows have now, in order
  def current_positions
    @current_positions ||= @lane_assignments.map { |la| [la.heat, la.lane] }.sort
  end

  def positions_in_new_order
    @lane_assignments.zip(current_positions).to_h
  end

  def positions_moving_one_row
    index = @ids.index(@moved_id)
    moved = @lane_assignments[index]
    return {} if current_positions.index([moved.heat, moved.lane]) == index

    # the moved row joins the heat which was at the place where it was dropped
    heat = current_positions[index].first
    above = @lane_assignments[index - 1] if index.positive?
    below = @lane_assignments[index + 1]
    lane = above&.heat == heat ? above.lane + 1 : [below.lane - 1, 1].max

    positions = { moved => [heat, lane] }
    @lane_assignments.drop(index + 1).each do |la|
      break unless la.heat == heat && la.lane <= lane

      lane += 1
      positions[la] = [heat, lane]
    end
    positions
  end

  def save(positions)
    changed = positions.reject { |la, position| [la.heat, la.lane] == position }

    LaneAssignment.transaction(requires_new: true) do
      # Clear the lanes first, so that rows can trade places without breaking
      # the unique index on (competition, heat, lane)
      changed.each_key { |la| la.update_columns(lane: nil) }
      changed.each do |la, (heat, lane)|
        la.assign_attributes(heat: heat, lane: lane)
        la.save!(validate: false)
      end
    end
  end
end
