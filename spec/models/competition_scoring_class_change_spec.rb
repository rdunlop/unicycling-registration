require 'spec_helper'

# Rollbar #971: "undefined method 'points' for nil" on Set Places, after a
# competition's scoring class was changed.
describe Competition do
  let(:competition) { FactoryBot.create(original_competition) }
  let(:competitor) { FactoryBot.create(:event_competitor, competition: competition) }

  # Enter a result and read the answers, so that they are cached, then change the
  # scoring class later on.
  def change_scoring_class(new_scoring_class)
    FactoryBot.create(:time_result, competitor: competitor, minutes: 1, seconds: 2, thousands: 3)
    Competitor.find(competitor.id).has_result?
    Competitor.find(competitor.id).result

    travel(1.minute) do
      described_class.find(competition.id).update!(scoring_class: new_scoring_class)
    end
  end

  def reloaded_competitor
    Competitor.find(competitor.id)
  end

  ["Points Low to High", "Trials"].each do |new_scoring_class|
    context "when changing from Shortest Time to #{new_scoring_class}" do
      let(:original_competition) { :timed_competition }

      before { change_scoring_class(new_scoring_class) }

      it "can set places" do
        expect { described_class.find(competition.id).place_all }.not_to raise_error
      end

      it "reports no result" do
        expect(reloaded_competitor).not_to have_result
        expect(reloaded_competitor.result).to be_nil
      end
    end
  end

  context "when changing from Points to Shortest Time" do
    let(:original_competition) { :ranked_competition }

    before { change_scoring_class("Shortest Time") }

    it "counts the times already entered" do
      expect(reloaded_competitor).to have_result
      expect(reloaded_competitor.result).to eq("01:02.003")
      expect(reloaded_competitor.comparable_score).to eq(62_003)
    end
  end
end
