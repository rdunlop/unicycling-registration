require "spec_helper"

describe "registrants/_online_waiver" do
  let(:waiver_text) do
    "First <script>alert('x')</script> line\nSecond line\r\n\r\n<img src=x onerror=alert(1)> Paragraph & more"
  end
  let(:form) { ActionView::Helpers::FormBuilder.new(:registrant, Registrant.new, view, {}) }

  before do
    assign(:config, FactoryBot.create(:event_configuration, custom_waiver_text: waiver_text))
    render partial: "registrants/online_waiver", locals: { f: form }
  end

  it "shows HTML in the waiver as text" do
    assert_select "#waiver_text_box script", count: 0
    assert_select "#waiver_text_box img", count: 0
    expect(rendered).to include("&lt;script&gt;alert(&#39;x&#39;)&lt;/script&gt;")
    expect(rendered).to include("&lt;img src=x onerror=alert(1)&gt; Paragraph &amp; more")
  end

  it "keeps paragraphs and line breaks" do
    assert_select "#waiver_text_box p", count: 2
    assert_select "#waiver_text_box p br", count: 1
  end
end
