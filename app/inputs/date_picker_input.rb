# Public: The browser's own date field, filled with the stored value
class DatePickerInput < SimpleForm::Inputs::StringInput
  def input_html_options
    { type: "date", value: object.send(attribute_name)&.strftime("%Y-%m-%d") }
  end
end
