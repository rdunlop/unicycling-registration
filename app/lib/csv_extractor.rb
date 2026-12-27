require 'csv'
# NOTE: This returns an array of hashes, and is used by the ImportsTable/Imports controller
class CsvExtractor
  attr_accessor :file

  def initialize(file)
    @file = file
  end

  def extract_csv
    if file.respond_to?(:tempfile)
      upload_file = file.tempfile
    else
      upload_file = file
    end

    col_sep = Importers::CsvSeparatorDetector.new(File.binread(upload_file)).separator
    results = []
    CSV.foreach(upload_file, headers: true, col_sep: col_sep) do |row|
      results << row.to_hash
    end
    results
  end
end
