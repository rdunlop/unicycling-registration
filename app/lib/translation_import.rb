# Loads config/locales into Tolk at deploy, without overwriting translators' work.
#
# Tolk's own sync replaces the database text with the file text. Here English
# still comes from the files, but other languages only get the text which the
# database does not have yet.
class TranslationImport
  def initialize(output: $stdout)
    @output = output
  end

  def run
    Tolk::Locale.locales_config_path = Rails.root.join("config/locales")
    primary_locale_name = Tolk::Locale.primary_locale_name
    translations = Tolk::Locale.load_translations_from_disk

    (translations.keys - [primary_locale_name]).each do |locale_name|
      translations[locale_name] = without_translated(locale_name, translations[locale_name])
    end

    Tolk::Locale.sync_from_disk(translations, primary_locale_name)
  end

  private

  # The file entries which the database has no text for
  def without_translated(locale_name, entries)
    database = database_texts(locale_name)
    different = entries.count { |key, value| database.key?(key) && normalize(database[key]) != normalize(value) }
    @output.puts "#{locale_name}: kept #{different} translation(s) that differ from the files"

    entries.except(*database.keys)
  end

  # { key => text } for every non-empty translation of a language
  def database_texts(locale_name)
    Tolk::Translation.joins(:locale, :phrase)
                     .where(tolk_locales: { name: locale_name })
                     .pluck("tolk_phrases.key", :text)
                     .reject { |_key, text| empty?(text) }
                     .to_h
  end

  # `false` is a translation, so this is not `blank?`
  def empty?(text)
    text.nil? || text == ""
  end

  # Ignore differences in type, line endings and surrounding space
  def normalize(value)
    case value
    when Hash then value.to_h { |key, item| [key.to_s, normalize(item)] }
    when Array then value.map { |item| normalize(item) }
    else value.to_s.gsub("\r\n", "\n").strip
    end
  end
end
