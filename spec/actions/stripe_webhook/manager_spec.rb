require 'spec_helper'

describe StripeWebhook::Manager, :stripe do
  let(:manager) { described_class.new("sk_test_fake", "example.com") }
  let(:endpoint) { { id: "we_123", object: "webhook_endpoint", url: "example.com/webhook/endpoint" } }

  it "registers the endpoint and returns its signing secret" do
    stub_stripe_api([200, endpoint.merge(secret: "whsec_123")])

    expect(manager.register_callback.secret).to eq("whsec_123")

    request = stripe_requests.sole
    expect(request).to have_attributes(http_method: :post, path: "/v1/webhook_endpoints")
    expect(request.params).to eq(
      "url" => "example.com/webhook/endpoint",
      "enabled_events" => { "0" => "checkout.session.completed" },
      "api_version" => "2019-12-03"
    )
  end

  it "finds its endpoint in the list and deletes it" do
    stub_stripe_api(
      [200, { object: "list", data: [endpoint], has_more: false, url: "/v1/webhook_endpoints" }],
      [200, { id: "we_123", object: "webhook_endpoint", deleted: true }]
    )

    manager.unregister_callback

    expect(stripe_requests.map { |r| [r.http_method, r.path] }).to eq(
      [[:get, "/v1/webhook_endpoints"], [:delete, "/v1/webhook_endpoints/we_123"]]
    )
  end
end
