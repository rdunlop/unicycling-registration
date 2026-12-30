# == Schema Information
#
# Table name: lane_assignments
#
#  id             :integer          not null, primary key
#  competition_id :integer
#  heat           :integer
#  lane           :integer
#  created_at     :datetime
#  updated_at     :datetime
#  competitor_id  :integer
#
# Indexes
#
#  index_lane_assignments_on_competition_id                    (competition_id)
#  index_lane_assignments_on_competition_id_and_heat_and_lane  (competition_id,heat,lane) UNIQUE
#

require 'spec_helper'

describe HeatsController do
  before do
    @competition = FactoryBot.create(:timed_competition, uses_lane_assignments: true)
    director = FactoryBot.create(:user)
    director.add_role(:director, @competition.event)
    sign_in director
    @reg = FactoryBot.create(:registrant)
    @competitor = FactoryBot.create(:event_competitor, competition: @competition)
    @competitor.members.first.update_attribute(:registrant_id, @reg.id)
  end

  describe "GET index" do
    before do
      allow_any_instance_of(Competitor).to receive(:best_time).and_return("2:20")
      get :index, params: { competition_id: @competition.id }
    end

    it "shows all competitors" do
      assert_select "td", @competitor.age.to_s
    end

    it "displays the best time for each competitor" do
      assert_select "td", "2:20"
    end
  end

  describe "GET new" do
    it "shows the requested lane_assignment form" do
      get :new, params: { competition_id: @competition.id }
      expect(response).to be_successful
    end
  end

  describe "POST create" do
    describe "with valid params" do
      it "calls the heat assignment creatorcreates" do
        allow_any_instance_of(HeatAssignmentCreator).to receive(:perform).and_return(true)
        post :create, params: { lanes: 1, competition_id: @competition.id, lane_order: "1 2 3 4 5 6 7 8" }

        expect(flash[:notice]).to match(/Created Heats/)
      end
    end

    describe "with invalid params" do
      describe "when the lane_number is invalid" do
        def do_action
          post :create, params: { competition_id: @competition.id, lanes: 0, lane_order: "1 2 3 4 5 6 7 8" }
        end

        it "returns an error" do
          do_action
          expect(flash[:alert]).to match(/Invalid number of lanes/)
        end

        it "doesn't change the number of lane assignments" do
          expect do
            do_action
          end.not_to change(LaneAssignment, :count)
        end
      end

      describe "when there are existing lane assignments" do
        before { allow_any_instance_of(Competition).to receive(:lane_assignments).and_return(["thing"]) }

        it "returns an error" do
          post :create, params: { competition_id: @competition.id, lanes: 5, lane_order: "1 2 3 4 5 6 7 8" }
          expect(flash[:alert]).to match(/Cannot auto-assign with existing Lane Assignments/)
        end
      end
    end
  end

  describe "with combined age groups" do
    let!(:entry_1) { FactoryBot.create(:age_group_entry, age_group_type: @competition.age_group_type, start_age: 0, end_age: 10) }
    let!(:entry_2) { FactoryBot.create(:age_group_entry, age_group_type: @competition.age_group_type, start_age: 11, end_age: 20) }
    let(:other_competitor) { FactoryBot.create(:event_competitor, competition: @competition) }
    let(:combination) { @competition.age_group_combinations.first }
    let!(:lane_assignment) { FactoryBot.create(:lane_assignment, competitor: @competitor, competition: @competition, heat: 1, lane: 1) }
    let!(:other_lane_assignment) { FactoryBot.create(:lane_assignment, competitor: other_competitor, competition: @competition, heat: 1, lane: 2) }

    before do
      @competitor.update_column(:age_group_entry_id, entry_1.id)
      other_competitor.update_column(:age_group_entry_id, entry_2.id)
      new_combination = @competition.age_group_combinations.create!
      new_combination.age_group_combination_entries.create!(age_group_entry: entry_1)
      new_combination.age_group_combination_entries.create!(age_group_entry: entry_2)
    end

    describe "GET set_sort" do
      render_views

      it "lists the lane assignments of every entry of the combination" do
        get :set_sort, params: { competition_id: @competition.id, age_group_id: combination.to_age_group_param }

        expect(response).to be_successful
        expect(response.body).to include("age_group_entry_#{lane_assignment.id}", "age_group_entry_#{other_lane_assignment.id}")
      end

      it "does not find a combined entry on its own" do
        expect do
          get :set_sort, params: { competition_id: @competition.id, age_group_id: entry_1.to_age_group_param }
        end.to raise_error(ActiveRecord::RecordNotFound)
      end
    end

    describe "POST sort" do
      it "accepts the combination" do
        post :sort, params: { competition_id: @competition.id, age_group_id: combination.to_age_group_param, age_group_entry: [lane_assignment.id, other_lane_assignment.id] }, format: :js

        expect(response).to be_successful
      end
    end
  end

  describe "POST sort" do
    let(:age_group_entry) { FactoryBot.create(:age_group_entry, age_group_type: @competition.age_group_type) }
    let!(:rows) { [assignment(1, 1), assignment(1, 2), assignment(2, 1), assignment(2, 2)] }

    def assignment(heat, lane, competition: @competition, age_group: age_group_entry)
      competitor = FactoryBot.create(:event_competitor, competition: competition)
      competitor.update_column(:age_group_entry_id, age_group.id)
      FactoryBot.create(:lane_assignment, competition: competition, competitor: competitor, heat: heat, lane: lane)
    end

    def sort(order, **options)
      post :sort, params: { competition_id: @competition.id, age_group_id: age_group_entry.to_age_group_param, age_group_entry: order.map(&:id), **options }, format: :js
    end

    def positions
      rows.map { |row| [row.reload.heat, row.lane] }
    end

    it "gives the rows, in their new order, the existing heats and lanes" do
      a, b, c, d = rows
      sort([d, a, b, c])

      expect(response).to be_successful
      expect(positions).to eq([[1, 2], [2, 1], [2, 2], [1, 1]])
    end

    describe "with move_lane" do
      it "puts a row moved down to another heat after the row above it" do
        a, b, c, d = rows
        sort([b, c, a, d], move_lane: "1", moved_id: a.id)

        expect(response).to be_successful
        expect(positions).to eq([[2, 2], [1, 2], [2, 1], [2, 3]])
      end

      it "puts a row moved up to another heat before the row below it" do
        a, b, c, d = rows
        sort([a, d, b, c], move_lane: "1", moved_id: d.id)

        expect(response).to be_successful
        expect(positions).to eq([[1, 1], [1, 3], [2, 1], [1, 2]])
      end

      it "moves a row to the top, shifting only as far as the next free lane" do
        a, b, c, d = rows
        b.update_column(:lane, 3)
        sort([b, a, c, d], move_lane: "1", moved_id: b.id)

        expect(response).to be_successful
        expect(positions).to eq([[1, 2], [1, 1], [2, 1], [2, 2]])
      end

      it "saves nothing if the moved row is not named" do
        a, b, c, d = rows

        expect { sort([b, a, c, d], move_lane: "1") }.not_to(change { positions })
        expect(response).to have_http_status(:unprocessable_content)
      end

      it "saves nothing if a lane it needs is used by another age group" do
        other_age_group = FactoryBot.create(:age_group_entry, age_group_type: @competition.age_group_type, start_age: 101, end_age: 110)
        assignment(1, 3, age_group: other_age_group)
        a, b, c, d = rows

        expect { sort([b, a, c, d], move_lane: "1", moved_id: a.id) }.not_to(change { positions })
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("already taken")
      end
    end

    it "does not change the lanes of another competition" do
      other = assignment(1, 1, competition: FactoryBot.create(:timed_competition))
      a = rows.first

      expect { sort([other, a]) }.not_to(change { [positions, other.reload.heat, other.lane] })
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "#destroy_all" do
    before { FactoryBot.create(:lane_assignment, competitor: @competitor, competition: @competition) }

    it "removes all lane assignments" do
      expect do
        delete :destroy_all, params: { competition_id: @competition.id }
      end.to change(LaneAssignment, :count).by(-1)
    end
  end
end
