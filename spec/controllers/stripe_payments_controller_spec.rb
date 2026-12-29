require 'spec_helper'

describe StripePaymentsController, :stripe do
  let(:payment) { FactoryBot.create(:payment, transaction_id: nil) }

  before do
    config = EventConfiguration.singleton
    config.update(FactoryBot.attributes_for(:event_configuration, paypal_account: nil))
    # update_columns, so that no webhook is registered
    config.update_columns(stripe_secret_key: "sk_test_fake", stripe_public_key: "pk_test_fake")
    FactoryBot.create(:payment_detail, payment: payment, amount: 20.00)
  end

  describe "POST stripe" do
    it "completes the payment when the charge is captured" do
      stub_stripe_api([200, { id: "ch_123", object: "charge", captured: true }])

      post :stripe, params: { id: payment.to_param, stripeToken: "tok_visa" }

      expect(response).to redirect_to(success_payments_path)
      expect(payment.reload).to have_attributes(completed: true, transaction_id: "ch_123")

      request = stripe_requests.sole
      expect(request).to have_attributes(http_method: :post, path: "/v1/charges")
      expect(request.params).to include(
        "amount" => "2000",
        "currency" => "USD",
        "source" => "tok_visa",
        "metadata" => include("payment_id" => payment.id.to_s)
      )
    end

    it "leaves the payment incomplete when the card is declined" do
      stub_stripe_api([402, { error: { type: "card_error", code: "card_declined", message: "Your card was declined." } }])

      post :stripe, params: { id: payment.to_param, stripeToken: "tok_chargeDeclined" }

      expect(response).to redirect_to(payment_path(payment))
      expect(flash[:alert]).to eq("Error processing payment Your card was declined.")
      expect(payment.reload.completed).to eq(false)
    end
  end
end
