# Translates the optional "Status" column of a Points (ExternalResult) CSV import.
# - blank => "active"
# - any of ExternalResult.status_values (case-insensitive) => the canonical value
# - anything else => nil (invalid)
class Importers::StatusTranslation::ExternalResult
  def self.translate(status)
    return "active" if status.blank?

    ::ExternalResult.status_values.find { |value| value.casecmp?(status.strip) }
  end
end
