require 'spec_helper'
require 'rake'

describe "rake import_translations_from_yml" do
  let(:files) do
    {
      "en" => { "greeting" => "Hello", "farewell" => "Goodbye" },
      "de" => { "greeting" => "Hallo" },
      "fr" => { "greeting" => "Bonjour" }
    }
  end

  before do
    Rails.application.load_tasks unless Rake::Task.task_defined?("import_translations_from_yml")
    allow(Tolk::Locale).to receive(:load_translations_from_disk) { files.deep_dup }
  end

  def run_import
    Rake::Task["import_translations_from_yml"].execute
  end

  def translation(locale, key)
    Tolk::Locale.find_by!(name: locale).translations.joins(:phrase).find_by(tolk_phrases: { key: key })
  end

  def translator_changes(locale, key, text)
    record = translation(locale, key)
    record.text = text
    record.save!
  end

  context "after a first import" do
    before do
      # the first import, which is only setup
      allow($stdout).to receive(:write)
      run_import
      allow($stdout).to receive(:write).and_call_original
    end

    it "keeps a translator's change" do
      translator_changes("de", "greeting", "Servus")

      expect { run_import }.to output.to_stdout

      expect(translation("de", "greeting").text).to eq("Servus")
    end

    it "prints one summary line per language" do
      translator_changes("de", "greeting", "Servus")

      expect { run_import }.to output(
        satisfy do |out|
          out.lines.grep(/\Ade: /) == ["de: kept 1 translation(s) that differ from the files\n"] &&
            out.lines.grep(/\Afr: /) == ["fr: kept 0 translation(s) that differ from the files\n"]
        end
      ).to_stdout
    end

    it "adds text which is missing from the database" do
      translator_changes("de", "greeting", "Servus")
      files["de"]["farewell"] = "Tschüss"

      expect { run_import }.to output.to_stdout

      expect(translation("de", "farewell").text).to eq("Tschüss")
      expect(translation("de", "greeting").text).to eq("Servus")
    end

    it "fills in an empty translation from the files" do
      translation("de", "greeting").update_column(:text, "")

      expect { run_import }.to output.to_stdout

      expect(translation("de", "greeting").text).to eq("Hallo")
    end

    it "takes English from the files, and flags the kept translation for review" do
      translator_changes("de", "greeting", "Servus")
      translator_changes("en", "greeting", "Howdy")
      files["en"]["greeting"] = "Hi"

      expect { run_import }.to output.to_stdout

      expect(translation("en", "greeting").text).to eq("Hi")
      expect(translation("de", "greeting")).to have_attributes(text: "Servus", primary_updated: true)
    end
  end
end
