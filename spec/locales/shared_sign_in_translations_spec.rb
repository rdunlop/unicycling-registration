require "spec_helper"

# A deploy imports only what the files hold, so a text which is missing here
# shows in English
RSpec.describe "The translations of the shared sign-in" do
  english_files = %w[
    auth/context
    auth/conventions
    auth/placeholders
    auth/registrations
    auth/screens
    auth/sign_outs
    devise/shared/password_warning
    nav_bar/conventions_menu
    sso/sessions/failure
    user_conventions/leave
  ]

  # Every text of a file, by its full key, without the language
  def texts(file, language)
    flatten(YAML.load_file(Rails.root.join("config/locales/views/#{file}.#{language}.yml")).fetch(language))
  end

  def flatten(tree, prefix = nil)
    tree.each_with_object({}) do |(key, value), result|
      name = [prefix, key].compact.join(".")
      value.is_a?(Hash) ? result.merge!(flatten(value, name)) : result[name] = value
    end
  end

  def placeholders(text)
    text.to_s.scan(/%\{\w+\}/).sort
  end

  english_files.each do |file|
    %w[fr de es it da].each do |language|
      it "has every text of #{file} in #{language}, with the same placeholders" do
        english = texts(file, "en")
        translated = texts(file, language)

        expect(english.keys - translated.keys).to be_empty
        english.each do |key, text|
          expect(translated[key]).to be_present, key
          expect(placeholders(translated[key])).to eq(placeholders(text)), key
          expect(translated[key]).not_to include("UDA"), key
        end
      end
    end
  end
end
