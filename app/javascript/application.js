// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "controllers"

import "trix"
// These set window.jQuery, window.Foundation and window.Sortable, which
// legacy_application.js (a deferred script, run after this) and .js.erb responses use.
// jQuery must come before Foundation.
import "jquery"
import "foundation-sites"
import "sortablejs"
import "@rails/actiontext"

// Start the Foundation javascript code
$(function(){ $(document).foundation(); });
