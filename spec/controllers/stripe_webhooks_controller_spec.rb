require 'spec_helper'

describe StripeWebhooksController do
  let(:secret) { "whsec_test_fake" }
  let(:payment) { FactoryBot.create(:payment, transaction_id: nil) }

  # shaped like the events of an endpoint registered with API version 2019-12-03
  let(:payload) do
    {
      id: "evt_123",
      object: "event",
      api_version: "2019-12-03",
      type: "checkout.session.completed",
      data: {
        object: {
          id: "cs_test_123",
          object: "checkout.session",
          client_reference_id: payment.invoice_id,
          payment_intent: "pi_123"
        }
      }
    }.to_json
  end

  before do
    config = EventConfiguration.singleton
    config.update(FactoryBot.attributes_for(:event_configuration, paypal_account: nil))
    # update_columns, so that no webhook is registered
    config.update_columns(stripe_secret_key: "sk_test_fake", stripe_webhook_secret: secret)
    FactoryBot.create(:payment_detail, payment: payment, amount: 20.00)
  end

  def deliver(signed_with:, at: Time.current)
    signature = Stripe::Webhook::Signature.compute_signature(at, payload, signed_with)
    request.headers["Stripe-Signature"] = Stripe::Webhook::Signature.generate_header(at, signature)
    post :create, body: payload
  end

  describe "POST create" do
    it "completes the payment for a signed event" do
      deliver(signed_with: secret)

      expect(response).to be_successful
      expect(payment.reload).to have_attributes(completed: true, transaction_id: "pi_123")
    end

    it "rejects an event signed with another secret" do
      deliver(signed_with: "whsec_wrong")

      expect(response).to have_http_status(:not_found)
      expect(payment.reload.completed).to eq(false)
    end

    it "rejects a signature older than the tolerance" do
      deliver(signed_with: secret, at: 10.minutes.ago)

      expect(response).to have_http_status(:not_found)
      expect(payment.reload.completed).to eq(false)
    end
  end
end
