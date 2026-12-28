class Importers::Parsers::Csv < Importers::Parsers::Base
  attr_reader :results_displayer

  def initialize(file, results_displayer)
    super(file)
    @results_displayer = results_displayer
  end

  def extract_file
    Importers::CsvExtractor.new(file).extract_csv
  end

  def num_columns
    2 + results_displayer.form_label_symbols.count
  end

  def validate_contents
    return if dq_column_omitted?

    if file_contents.first.count < num_columns
      @errors << I18n.t("importers.parsers.not_enough_columns_csv")
    end
  end

  def process_row(row)
    # Put back the empty DQ column, so that the columns line up
    row = row.dup.insert(1, nil) if dq_column_omitted? && row.count == num_columns - 1

    time_entry = row[1] # dq column

    status = Importers::StatusTranslation::DqOrDnfOnly.translate(time_entry)
    result = {
      bib_number: row[0],
      status: status
    }

    column = 2
    results_displayer.form_label_symbols.each do |symbol|
      result[symbol] = row[column]
      column += 1
    end

    result
  end

  private

  # A file with no DQs or DNFs may leave out the DQ column entirely.
  # Every row must be one column short and have a number where the DQ would be,
  # so that a file which is missing some other column is still rejected.
  def dq_column_omitted?
    return @dq_column_omitted if defined?(@dq_column_omitted)

    @dq_column_omitted = file_contents.any? && file_contents.all? do |row|
      row.count == num_columns - 1 && row[1].to_s.strip.match?(/\A\d+\z/)
    end
  end
end
