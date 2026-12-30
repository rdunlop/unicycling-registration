// Fills an added lodging day row with the day after the row above it
$(document).ready(function() {
  $('#lodging_days').on('cocoon:after-insert', function(e, insertedItem) {
    var previous = insertedItem.prevAll("tr").first().find("input[type='date']")[0];
    // valueAsNumber is midnight UTC of the date, or NaN when the field is blank
    if (previous && !isNaN(previous.valueAsNumber)) {
      insertedItem.find("input[type='date']")[0].valueAsNumber = previous.valueAsNumber + 24 * 60 * 60 * 1000;
    }
  });
});
