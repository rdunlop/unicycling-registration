require 'spec_helper'

# Downloading a LIF file from a URL, with only the HTTP connection stubbed, so
# that the Down gem runs for real.
describe HeatReviewController do
  let(:competition) { FactoryBot.create(:timed_competition, uses_lane_assignments: true) }
  let(:file_url) { "https://example.com/heat-01.lif" }

  before do
    director = FactoryBot.create(:user)
    director.add_role(:director, competition.event)
    sign_in director

    allow_any_instance_of(Net::HTTP).to receive(:start)
    allow_any_instance_of(Net::HTTP).to receive(:finish)
  end

  def stub_response(response_class, code, message, body: "")
    response = response_class.new("1.1", code, message)
    allow(response).to receive(:read_body).and_yield(body)
    allow_any_instance_of(Net::HTTP).to receive(:request) do |_http, _request, &block|
      block.call(response)
    end
  end

  def import_from_url
    post :import_lif_from_url, params: { heat: 1, competition_id: competition.id, file_url: file_url }
  end

  shared_examples "a failed download" do
    it "shows an error and imports nothing" do
      expect { import_from_url }.not_to change(HeatLaneResult, :count)

      expect(flash[:alert]).to eq("Error importing file. Does it exist at specified location '#{file_url}'?")
      expect(response).to redirect_to(competition_heat_review_path(competition, 1))
    end
  end

  describe "when the file is downloaded" do
    before do
      stub_response(Net::HTTPOK, "200", "OK", body: file_fixture("test2.lif").binread)
    end

    it "imports the rows of the file" do
      expect { import_from_url }.to change(HeatLaneResult, :count).by(4)

      expect(flash[:notice]).to eq("Successfully imported 4 rows")
      expect(HeatLaneResult.order(:lane).map(&:lane)).to eq([1, 2, 3, 4])
      expect(response).to redirect_to(competition_heat_review_path(competition, 1))
    end
  end

  describe "when the file does not exist" do
    before { stub_response(Net::HTTPNotFound, "404", "Not Found") }

    it_behaves_like "a failed download"
  end

  describe "when the connection times out" do
    before { allow_any_instance_of(Net::HTTP).to receive(:start).and_raise(Net::OpenTimeout) }

    it_behaves_like "a failed download"
  end

  describe "when reading the response times out" do
    before { allow_any_instance_of(Net::HTTP).to receive(:request).and_raise(Net::ReadTimeout) }

    it_behaves_like "a failed download"
  end
end
