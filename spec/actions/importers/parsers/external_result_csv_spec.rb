require 'spec_helper'

describe Importers::Parsers::ExternalResultCsv do
  let(:importer) { described_class.new(sample_input) }

  let(:test_file) { file_fixture("external_results.csv") }
  let(:sample_input) { Rack::Test::UploadedFile.new(test_file, "text/plain") }

  it "can process external result csv file" do
    input_data = importer.extract_file
    expect(input_data.count).to eq(4)

    expect(input_data[0]).to eq(["101", "27.60616904"])
    expect(input_data[1]).to eq(["102", "24.16784013"])
    expect(input_data[2]).to eq(["103", "23.51619451"])
    expect(input_data[3]).to eq(["104", "62.36747621"])
  end

  it "has valid headers" do
    expect(importer).to be_valid_file
  end

  it "can convert a row" do
    result = importer.process_row(["101", "27.60616904"])

    expect(result).to eq(
      bib_number: "101",
      points: "27.60616904",
      details: nil,
      status: "active"
    )
  end

  it "converts a row with a DQ status" do
    result = importer.process_row(["101", "27.6", "Fell", "DQ"])

    expect(result).to eq(
      bib_number: "101",
      points: "27.6",
      details: "Fell",
      status: "DQ"
    )
  end

  it "accepts the status case-insensitively" do
    expect(importer.process_row(["101", "27.6", nil, " dq "])[:status]).to eq("DQ")
    expect(importer.process_row(["101", "27.6", nil, "Active"])[:status]).to eq("active")
  end

  it "treats an empty status as active" do
    expect(importer.process_row(["101", "27.6", nil, ""])[:status]).to eq("active")
  end

  context "with a status column" do
    let(:test_file) { file_fixture("external_results_with_status.csv") }

    it "is valid and reads the statuses" do
      expect(importer).to be_valid_file
      statuses = importer.file_contents.map { |row| importer.process_row(row)[:status] }
      expect(statuses).to eq(%w[active DQ DQ active])
    end
  end

  context "with an invalid status" do
    let(:test_file) { file_fixture("external_results_with_invalid_status.csv") }

    it "is not valid and reports the offending line" do
      expect(importer).not_to be_valid_file
      expect(importer.errors).to eq(['Invalid status "DNS" on line 2 (ID 102). Allowed values: active, DQ (or empty for active)'])
    end
  end
end
