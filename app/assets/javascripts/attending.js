// Unticking an event clears the details which were entered for it
$(document).on("click", ".primary_checkbox", function() {
  if ($(this).prop("checked")) return;

  const row = $(this).closest("tr.event");
  row.find("select, input[type='text']").val("");
  row.find("input[type='checkbox']").prop("checked", false);
});

$(document).ready(function() {
  $(".disabled_event input, .disabled_event select").each(function() {
    $(this)[0].disabled = "disabled"; // This is where I'm trying to disable the input buttons
  });
});
