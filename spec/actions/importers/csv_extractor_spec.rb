require 'spec_helper'

describe Importers::CsvExtractor do
  it "can extract csv for normal race results" do
    sample_file = file_fixture("sample_time_results_bib_101.txt")
    sample_input = Rack::Test::UploadedFile.new(sample_file, "text/plain")

    subject = described_class.new(sample_input)
    data = subject.extract_csv

    expect(data.count).to eq(1)
  end

  it "can extract CSV for a file with BOM encoding" do
    sample_file = file_fixture("with_bom.csv")
    sample_input = Rack::Test::UploadedFile.new(sample_file, "text/plain")

    subject = described_class.new(sample_input)
    data = subject.extract_csv

    expect(data.count).to eq(138)
    expect(data[0][0]).to eq("819")
  end

  it "can extract csv for lif race results" do
    sample_file = file_fixture("800m14.lif")
    sample_input = Rack::Test::UploadedFile.new(sample_file, "text/plain")

    subject = described_class.new(sample_input)
    data = subject.extract_csv

    expect(data.count).to eq(9) # includes header row
  end

  it "can extract csv for lif race results (exact)" do
    sample_file = file_fixture("test2.lif")
    sample_input = Rack::Test::UploadedFile.new(sample_file, "text/plain")

    subject = described_class.new(sample_input)
    data = subject.extract_csv

    expect(data.count).to eq(5) # 5 lines, including header
  end

  it "can extract data for timing guys" do
    sample_file = file_fixture("sample_chip_data.csv")
    sample_input = Rack::Test::UploadedFile.new(sample_file, "text/plain")

    subject = described_class.new(sample_input, separator: ";")
    data = subject.extract_csv

    expect(data.count).to eq(2) # 2 lines, including header
    expect(data[1].count).to eq(4)
  end

  it "can extract data for swiss data" do
    sample_file = file_fixture("swiss_heat_with_dq.tsv")
    sample_input = Rack::Test::UploadedFile.new(sample_file, "text/plain")

    subject = described_class.new(sample_input, separator: "\t")
    data = subject.extract_csv

    expect(data.count).to eq(3) # 2 lines, including header
    expect(data[1].count).to eq(8)
  end

  it "can handle files with extra newlines" do
    sample_file = file_fixture("sample_time_results_bib_101_extra_lines.txt")
    sample_input = Rack::Test::UploadedFile.new(sample_file, "text/plain")

    subject = described_class.new(sample_input)
    data = subject.extract_csv

    expect(data.count).to eq(1)
  end

  it "auto-detects a semicolon-separated file" do
    sample_file = file_fixture("sample_tier_assignments_semicolon.txt")
    sample_input = Rack::Test::UploadedFile.new(sample_file, "text/plain")

    data = described_class.new(sample_input).extract_csv

    expect(data).to eq(
      [
        ["Id", "Tier", "Tier Description"],
        ["101", "1", "1 lap"],
        ["102", "1", "1,5 laps"]
      ]
    )
  end

  it "auto-detects a comma-separated file" do
    sample_file = file_fixture("sample_tier_assignments.txt")
    sample_input = Rack::Test::UploadedFile.new(sample_file, "text/plain")

    data = described_class.new(sample_input).extract_csv

    expect(data.first).to eq(["Id", "Tier", "Tier Description"])
  end
end
