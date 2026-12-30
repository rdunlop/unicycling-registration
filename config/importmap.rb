# Pin npm packages by running ./bin/importmap

pin "application", preload: true
pin "@hotwired/stimulus", to: "stimulus.min.js", preload: true
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js", preload: true
pin_all_from "app/javascript/controllers", under: "controllers"
pin "trix"
pin "@rails/actiontext", to: "actiontext.esm.js", preload: true
pin "@rails/activestorage", to: "activestorage.esm.js", preload: true

# Libraries whose browser builds are committed in vendor/javascript. The version
# comment is what `bin/importmap audit` reads, and the pin is named after the npm
# package, so that the right package is looked up.
# These are the plain builds which set window.jQuery, window.Foundation and
# window.Sortable, for legacy_application.js and the .js.erb responses. Don't use
# `bin/importmap pin`, `update` or `pristine` on them: those fetch ES module
# builds which set no globals. To upgrade one, copy the new build from npm and
# change the file name and the version here.
# Foundation's styles still come from foundation-rails, so keep it on the same version.
pin "jquery", to: "jquery-1.12.4.min.js" # @1.12.4
pin "foundation-sites", to: "foundation-sites-6.6.2.min.js" # @6.6.2
pin "sortablejs", to: "sortablejs-1.15.6.min.js" # @1.15.6
