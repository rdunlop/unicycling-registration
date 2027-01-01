# Be sure to restart your server when you modify this file.
# Version of your assets, change this if you want to expire all your assets.
Rails.application.config.assets.version = '1.0'

# importmap-rails adds app/javascript to Sprockets' asset *paths* (so files can be
# found) but does not add individual files to the precompile list. Without this,
# Stimulus controllers 404 in production/staging where config.assets.compile = false.
Rails.application.config.assets.precompile += Dir.glob("app/javascript/controllers/**/*.js").map { |f| f.sub("app/javascript/", "") }

# Avo ships its CSS already built and minified, using media query syntax such as
# `(width >= 30rem)` which SassC cannot parse. DataTables' stylesheet, copied into
# vendor/assets, has `rgb(var(--name))`, which SassC cannot parse either; that is
# why it is linked on its own rather than required by application.scss. Leave both
# alone and keep compressing our own.
unless Rails.env.development?
  Rails.application.config.assets.css_compressor = lambda do |input|
    next input[:data] if input[:filename].start_with?("#{Avo::Engine.root}/", Rails.root.join('vendor/assets/stylesheets/').to_s)

    Sprockets::SassCompressor.call(input)
  end
end
