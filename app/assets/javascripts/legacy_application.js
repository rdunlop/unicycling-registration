// This is a manifest file that'll be compiled into application.js, which will include all the files
// listed below.
//
// Any JavaScript/Coffee file within this directory, lib/assets/javascripts, vendor/assets/javascripts,
// or vendor/assets/javascripts of plugins, if any, can be referenced here using a relative path.
//
// It's not advisable to add code directly here, but if you do, it'll appear at the bottom of the
// the compiled file.
//
// WARNING: THE FIRST BLANK LINE MARKS THE END OF WHAT'S TO BE PROCESSED, ANY BLANK LINE SHOULD
// GO AFTER THE REQUIRES BELOW.
//
//= require jquery_ujs
//= require select2
//= require select2_locale_fr
//= require select2_locale_de
//= require select2_locale_hu
//= require select2_locale_es
//= require select2_locale_ko
//= require select2_locale_ja
//= require select2_locale_it
//= require select2_locale_da
//= require select2_locale_nl
// NOTE: not available select2_locale_ja
//= require cocoon
//= require datatables_sorting
//= require jquery.are-you-sure

//= require attending
//= require block_displayer
// A $(...) callback runs at once if jQuery is already ready, so a file has to be
// required after the files which declare what its callbacks use.
//= require block_visible_based_on_select
//= require block_visible
//= require chosen_enabler
//= require competitors
//= require flash_highlight
//= require inline_editor
//= require input_enabler
//= require lane_assignment
//= require lodging_adder
//= require payments
//= require registrants
//= require reorder_rows
//= require total_calculator
//= require total_cost
//= require organization_member_refresher
//= require visibility_toggler

// NOTE This file does NOT include wysiwyg.js

$(document).ready(function() {
  // this conflicts with using a password manager on the log-in page
  $('form').not(".no_dirty_check").areYouSure();
});

/* Generic sorting dataTable */
$(document).ready(function() {
  $(".sortable").each(function() {
    new DataTable(this, {
      searching: $(this).hasClass('searchable'),
      info: false,
      paging: false,
      autoWidth: false,
      orderClasses: false,
      // Rows with the same value come in the order of the first column
      orderFixed: { post: [[0, 'asc']] },
      orderDescReverse: false,
      // which is not a column to mark as sorted, unless it was the one clicked
      drawCallback: function() {
        const api = this.api();
        const order = api.order();
        if (order.length && order[0][0] !== 0 && !order.some(function(entry) { return entry[0] === 0; })) {
          api.column(0).header().classList.remove('dt-ordering-asc', 'dt-ordering-desc');
        }
      },
      // A click switches between ascending and descending, without a third, unsorted step
      columnDefs: [{ targets: '_all', orderSequence: ['asc', 'desc'] }].concat(sortableColumnTypes(this))
    });
  });
});

$(document).ready(function(e) {
  var init_new_row = function(item) {
    new ChosenEnabler($(item).find(".chosen-select"));
    $(item).find("input[autofocus='autofocus']").focus();
  };

  $('FORM').each(function() {
    $(this).on('cocoon:after-insert', function(e, added_item) {
      init_new_row(added_item)
    });
  });
});


// Sorting the list

var get_sortable_string = function() {
  var sortable = $('.drag_drop_sortable');

  // matches jQuery UI's .sortable('serialize'): row id "age_group_entry_123" -> "age_group_entry[]=123"
  var parts = sortable.find('tr[id]').map(function() {
    var match = this.id.match(/^(.+)_(\d+)$/);
    return match ? match[1] + '[]=' + match[2] : null;
  }).get();

  var additional = "";
  if (sortable.data('additional')) {
    additional = $("#" + sortable.data('additional')).serialize();
    if (additional !== "") {
      additional = "&" + additional;
    }
  }

  return parts.join('&') + additional;
};

// Say that a new order was not saved, and put the dragged row back
var sort_failed = function(evt, request) {
  var list = $(evt.from);
  var rows = list.children().not(evt.item);
  if (evt.oldIndex < rows.length) {
    rows.eq(evt.oldIndex).before(evt.item);
  } else {
    list.append(evt.item);
  }

  // a 422 response explains why, in plain text
  var reason = request.status === 422 ? ' ' + request.responseText : '';
  $('<div class="alert-box callout alert sortable_error" role="alert">')
    .text('The new order was not saved.' + reason + ' Reload the page and try again.')
    .insertBefore(list.closest('table'));
};

var set_sortable = function() {
  $('.drag_drop_sortable').each(function() {
    Sortable.create(this, {
      direction: 'vertical',
      draggable: 'tr',
      onEnd: function(evt){
        if (evt.newIndex === evt.oldIndex) return; // order unchanged

        $('.sortable_error').remove();
        var moved = evt.item.id.match(/\d+$/);

        $.ajax({
          type: 'post',
          data: get_sortable_string() + (moved ? '&moved_id=' + moved[0] : ''),
          dataType: 'script',
          success: function(){
            flashHighlight($('.drag_drop_sortable'));
          },
          error: function(request){
            sort_failed(evt, request);
          },
          url: $('.drag_drop_sortable').data('target')});
      }
    });
  });
};
$(document).ready(function(){
  set_sortable();
});

// called from .js.erb responses, which execute in global scope
window.set_sortable = set_sortable;


$(function() {
  $(".not_qualified").each(function() {
    $(this).attr('title', 'Not Qualified');
  });
});

