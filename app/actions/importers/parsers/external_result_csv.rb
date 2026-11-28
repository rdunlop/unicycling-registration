class Importers::Parsers::ExternalResultCsv < Importers::Parsers::Base
  def extract_file
    Importers::CsvExtractor.new(file).extract_csv
  end

  def validate_contents
    if file_contents.first.count < 2 # columns 3 (details) and 4 (status) are optional
      @errors << I18n.t("importers.parsers.not_enough_columns_csv")
      return
    end

    validate_statuses
  end

  def process_row(raw)
    {
      bib_number: raw[0],
      points: raw[1],
      details: raw[2],
      status: Importers::StatusTranslation::ExternalResult.translate(raw[3])
    }
  end

  private

  def validate_statuses
    file_contents.each_with_index do |raw, index|
      next if Importers::StatusTranslation::ExternalResult.translate(raw[3]).present?

      @errors << I18n.t(
        "importers.parsers.external_result_csv.invalid_status",
        status: raw[3],
        line: index + 1,
        bib_number: raw[0],
        allowed: ExternalResult.status_values.join(", ")
      )
    end
  end
end
