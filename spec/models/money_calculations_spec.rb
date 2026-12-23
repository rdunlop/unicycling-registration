require "spec_helper"

# Pins the money behaviour that prices, payments, coupons and refunds rely on,
# so that an update of the money gems can't change an amount unnoticed.
describe "Money calculations" do
  include ApplicationHelper

  let(:expense_item) { FactoryBot.create(:expense_item, cost: 17.00, tax: 0.94) }
  let(:payment) { FactoryBot.create(:payment) }

  def detail(cents, attributes = {})
    FactoryBot.create(:payment_detail, payment: payment, amount_cents: cents, **attributes)
  end

  def refund(payment_detail, percentage)
    refund = FactoryBot.create(:refund, percentage: percentage)
    FactoryBot.create(:refund_detail, refund: refund, payment_detail: payment_detail)
    payment_detail.update!(refunded: true)
    payment_detail.reload
  end

  describe "configuration" do
    it "defaults to US dollars" do
      expect(Money.default_currency.iso_code).to eq("USD")
      expect(Money.new(100).currency.iso_code).to eq("USD")
    end

    it "rounds halves to the even cent" do
      expect(Money.rounding_mode).to eq(BigDecimal::ROUND_HALF_EVEN)
      expect((Money.new(125) * 0.5).cents).to eq(62)
      expect((Money.new(127) * 0.5).cents).to eq(64)
    end
  end

  describe "prices typed into a form" do
    {
      "12.50" => 1250,
      "$12.50" => 1250,
      "1,234.56" => 123_456,
      "10.125" => 1012,
      "10.135" => 1014,
      10.125 => 1012,
      20 => 2000
    }.each do |input, cents|
      it "stores #{input.inspect} as #{cents} cents" do
        expect(FactoryBot.create(:expense_item, cost: input).reload.cost_cents).to eq(cents)
      end
    end
  end

  describe "totals" do
    it "adds tax to the cost of an item" do
      expect(expense_item.total_cost.cents).to eq(1794)
      expect(FactoryBot.create(:registrant_expense_item, line_item: expense_item).total_cost.cents).to eq(1794)
    end

    it "adds up the details of a payment" do
      detail(8000)
      detail(49)

      expect(payment.reload.total_amount.cents).to eq(8049)
      # what the PayPal notification is compared against
      expect(payment.total_amount).to eq("80.49".to_f.to_money)
    end

    it "is zero for a payment without details" do
      expect(payment.total_amount.cents).to eq(0)
    end

    it "leaves free details out" do
      detail(8000)
      detail(500, free: true)

      expect(payment.reload.total_amount.cents).to eq(8000)
    end
  end

  describe "coupons" do
    let(:coupon_code) { FactoryBot.create(:coupon_code, price: "5.55") }

    before do
      FactoryBot.create(:coupon_code_expense_item, coupon_code: coupon_code, expense_item: expense_item)
    end

    it "replaces the price of the items it applies to" do
      discounted = detail(1794, line_item: expense_item)
      detail(999)

      expect(CouponApplier.new(payment.reload, coupon_code.code).perform).to be true

      expect(discounted.reload.amount_cents).to eq(555)
      expect(payment.reload.total_amount.cents).to eq(1554)
    end
  end

  describe "refunds" do
    # the refunded amount is rounded first, and the cost is what is left
    it "rounds a half cent of the refunded amount to the even cent" do
      refunded = refund(detail(125), 50)

      expect(refunded.amount_refunded.cents).to eq(62)
      expect(refunded.cost.cents).to eq(63)
    end

    it "rounds each refund before adding them up" do
      refund(detail(125), 50)
      refund(detail(125), 50)

      expect(payment.reload.total_amount.cents).to eq(126)
    end

    it "rounds a percentage which doesn't divide evenly" do
      refunded = refund(detail(999), 33)

      expect(refunded.amount_refunded.cents).to eq(330)
      expect(refunded.cost.cents).to eq(669)
    end

    it "leaves nothing to pay after a full refund" do
      expect(refund(detail(999), 100).cost.cents).to eq(0)
    end

    it "reports what remains of the refunded details" do
      payment.update!(completed: true)
      refund(detail(1000), 25)

      expect(Payment.total_refunded_amount.cents).to eq(750)
      expect(Payment.total_received.cents).to eq(750)
    end
  end

  describe "amounts as text" do
    before { FactoryBot.create(:event_configuration) }

    it "formats a price for the page" do
      expect(print_formatted_currency(Money.new(123_456))).to eq("$1,234.56 USD")
    end

    it "formats a half cent left by a refund" do
      expect(print_formatted_currency(Money.new(125) * 0.5)).to eq("$0.62 USD")
    end

    it "formats a price for PayPal" do
      amount = Money.new(123_456).format(separator: ".", symbol: nil, thousands_separator: nil)

      expect(amount).to eq("1234.56")
    end

    it "formats a price for an export" do
      expect(Money.new(123_456).to_s).to eq("1234.56")
    end
  end
end
