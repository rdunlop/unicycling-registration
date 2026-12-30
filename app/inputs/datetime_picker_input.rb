# Public: The browser's own date and time field, filled with the stored value.
# The value has no time zone: it is shown and saved in Time.zone, which is the
# convention's time zone.
class DatetimePickerInput < SimpleForm::Inputs::StringInput
  def input_html_options
    { type: "datetime-local", value: object.send(attribute_name)&.strftime("%Y-%m-%dT%H:%M") }
  end
end
