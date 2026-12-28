# Be sure to restart your server when you modify this file.
# Version of your assets, change this if you want to expire all your assets.
Rails.application.config.assets.version = '1.0'

# importmap-rails adds app/javascript to Sprockets' asset *paths* (so files can be
# found) but does not add individual files to the precompile list. Without this,
# Stimulus controllers 404 in production/staging where config.assets.compile = false.
Rails.application.config.assets.precompile += Dir.glob("app/javascript/controllers/**/*.js").map { |f| f.sub("app/javascript/", "") }

# Similarly, gem-vendored assets resolved via importmap (jquery, foundation from
# jquery-rails, foundation-rails gems) must be explicitly precompiled in production/staging.
Rails.application.config.assets.precompile += %w[jquery.js foundation.js]

# Avo ships its CSS already built and minified, using media query syntax such as
# `(width >= 30rem)` which SassC cannot parse. Leave Avo's files alone and keep
# compressing our own.
unless Rails.env.development?
  Rails.application.config.assets.css_compressor = lambda do |input|
    next input[:data] if input[:filename].start_with?("#{Avo::Engine.root}/")

    Sprockets::SassCompressor.call(input)
  end
end
