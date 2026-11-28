require 'spec_helper'

describe Importers::CsvSeparatorDetector do
  def detect(content)
    described_class.new(content).separator
  end

  it "detects comma-separated content" do
    expect(detect("101,1,1 lap\n102,2,2 laps\n")).to eq(",")
  end

  it "detects semicolon-separated content" do
    expect(detect("101;1;1 lap\n102;2;2 laps\n")).to eq(";")
  end

  it "detects semicolon-separated content using commas as decimal separator" do
    expect(detect("101;19,64;19,40\n102;20,1;disq\n")).to eq(";")
  end

  it "detects comma-separated content containing semicolons in quoted fields" do
    expect(detect("101,\"a;b;c\",1\n102,\"d;e;f\",2\n")).to eq(",")
  end

  it "detects comma-separated content with a varying number of columns" do
    expect(detect("0,0,0,800m 14,,,,,,,11:47:50.9326\n1,,1,,,,2:35.19,,2:35.190,,,,,,\n")).to eq(",")
  end

  it "handles quoted fields spanning multiple lines" do
    expect(detect("101;\"multi\nline, with comma\";1\n102;two;2\n")).to eq(";")
  end

  it "ignores blank lines" do
    expect(detect("\n\n101;1;1 lap\n\n102;2;2 laps\n")).to eq(";")
  end

  it "handles a BOM" do
    expect(detect("\xEF\xBB\xBF101;1\n102;2\n")).to eq(";")
  end

  it "handles ISO-8859-1 content" do
    expect(detect("101;R\xE9mi\n102;Andr\xE9\n".b)).to eq(";")
  end

  it "defaults to comma for single-column content" do
    expect(detect("101\n102\n")).to eq(",")
  end

  it "defaults to comma for empty content" do
    expect(detect("")).to eq(",")
  end
end
