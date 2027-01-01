// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "controllers"

import "trix"
// These set window.jQuery, window.Foundation, window.Sortable and window.DataTable, which
// legacy_application.js (a deferred script, run after this) and .js.erb responses use.
// jQuery must come before Foundation, and DataTables before its Foundation styling.
import "jquery"
import "foundation-sites"
import "sortablejs"
import "datatables.net"
import "datatables.net-zf"
import "@rails/actiontext"

// Start the Foundation javascript code
$(function(){ $(document).foundation(); });
