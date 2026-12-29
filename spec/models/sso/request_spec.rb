require "spec_helper"

RSpec.describe Sso::Request do
  let(:tenant) { Tenant.find_by!(subdomain: "testing") }
  let(:attributes) do
    { tenant: tenant, return_path: "/fr/registrants", state: "the-state", locale: :fr, intent: "sign_up", kiosk: true }
  end
  let(:token) { described_class.sign(**attributes) }

  def signed(payload, **options)
    described_class.verifier.generate(payload, **options)
  end

  it "carries what the convention asked for" do
    expect(described_class.verify(token)).to have_attributes(
      tenant: tenant, return_path: "/fr/registrants", state: "the-state", locale: "fr", intent: "sign_up", kiosk: true
    )
  end

  it "refuses a tampered request" do
    data, signature = token.split("--")
    forged = data.dup.tap { |copy| copy[20] = copy[20] == "A" ? "B" : "A" }

    expect(forged).not_to eq(data)
    expect(described_class.verify("#{forged}--#{signature}")).to be_nil
  end

  it "refuses a request signed for another purpose" do
    other = Rails.application.message_verifier(:other).generate({ "tenant_id" => tenant.id })

    expect(described_class.verify(other)).to be_nil
  end

  it "refuses nothing at all" do
    expect(described_class.verify(nil)).to be_nil
    expect(described_class.verify("rubbish")).to be_nil
    expect(described_class.verify(["a"])).to be_nil
  end

  it "expires after 15 minutes" do
    token

    travel(14.minutes) { expect(described_class.verify(token)).to be_present }
    travel(16.minutes) { expect(described_class.verify(token)).to be_nil }
  end

  it "refuses a convention which does not exist" do
    expect(described_class.verify(signed({ "tenant_id" => 0, "return_path" => "/" }))).to be_nil
  end

  it "checks the return path again when reading it" do
    token = signed({ "tenant_id" => tenant.id, "return_path" => "//evil.com" })

    expect(described_class.verify(token).return_path).to eq("/")
  end

  it "never signs a return path to another site" do
    token = described_class.sign(**attributes, return_path: "https://evil.com")

    expect(described_class.verifier.verified(token)["return_path"]).to eq("/")
  end

  it "drops a return path too long for the session cookie" do
    token = described_class.sign(**attributes, return_path: "/#{'a' * 3000}")

    expect(token.bytesize).to be <= Sso::Request::MAX_TOKEN_BYTESIZE
    expect(described_class.verify(token).return_path).to eq("/")
  end

  it "takes an unknown intent as signing in" do
    token = described_class.sign(**attributes, intent: "other")

    expect(described_class.verify(token).intent).to eq("sign_in")
  end
end
