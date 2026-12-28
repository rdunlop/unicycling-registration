require 'spec_helper'

# Rollbar #971: "undefined method 'points' for nil" on Set Places.
describe Competitor do
  # Two different instants within the same second
  let(:entered_at) { Time.zone.local(2026, 10, 25, 12, 0, 0) + 0.1.seconds }
  let(:removed_at) { entered_at + 0.5.seconds }

  shared_examples "a result removed in the same second it was read" do
    let(:competitor) { FactoryBot.create(:event_competitor, competition: competition) }

    before do
      travel_to(entered_at, with_usec: true) do
        FactoryBot.create(result_factory, competitor: competitor)
        described_class.find(competitor.id).has_result?
      end

      travel_to(removed_at, with_usec: true) do
        described_class.find(competitor.id).public_send(result_factory).destroy!
      end
    end

    it "no longer reports a result" do
      expect(described_class.find(competitor.id)).not_to have_result
      expect(described_class.find(competitor.id).result).to be_nil
    end

    it "can set places" do
      expect { Competition.find(competition.id).place_all }.not_to raise_error
    end
  end

  context "with an externally scored competition" do
    let(:competition) { FactoryBot.create(:ranked_competition) }
    let(:result_factory) { :external_result }

    it_behaves_like "a result removed in the same second it was read"
  end

  context "with a trials competition" do
    let(:competition) { FactoryBot.create(:trials_competition) }
    let(:result_factory) { :trials_result }

    it_behaves_like "a result removed in the same second it was read"
  end
end
