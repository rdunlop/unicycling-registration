require 'csv'

# Guesses the column separator of a CSV file.
#
# Depending on their locale, spreadsheet tools (e.g. Excel on Windows) export
# CSV files using either commas or semicolons. This class looks at the first
# lines of the content and picks the separator which splits them into the most
# consistent set of columns.
class Importers::CsvSeparatorDetector
  CANDIDATES = [",", ";"].freeze
  DEFAULT = ",".freeze
  SAMPLE_ROWS = 10

  def initialize(content)
    @content = content.to_s.dup.force_encoding(Encoding::BINARY)
  end

  def separator
    scores = CANDIDATES.index_with { |candidate| score(candidate) }
    # Single-column file (or unparseable sample): nothing to detect
    return DEFAULT if scores.values.max.last <= 1

    # On equal score, the last candidate wins: a semicolon-separated file often
    # contains commas as decimal separator, while the opposite is rare.
    CANDIDATES.max_by.with_index { |candidate, index| [scores[candidate], index] }
  end

  private

  # Returns [consistent, columns] so that a separator producing the same number
  # (> 1) of columns on each of the first rows is preferred, then the one producing the most columns.
  # Rows are read lazily, so only the beginning of the content is parsed.
  def score(candidate)
    rows = CSV.new(@content, col_sep: candidate).each.lazy.reject(&:empty?).first(SAMPLE_ROWS)
    counts = rows.map(&:size)
    min = counts.min || 0
    consistent = min > 1 && counts.uniq.size == 1
    [consistent ? 1 : 0, min]
  rescue CSV::MalformedCSVError, ArgumentError
    [0, 0]
  end
end
