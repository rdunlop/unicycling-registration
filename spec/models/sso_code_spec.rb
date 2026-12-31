require "spec_helper"

RSpec.describe SsoCode do
  let(:tenant) { Tenant.find_by!(subdomain: "testing") }
  let(:user) { FactoryBot.create(:user) }
  let(:sso_request) do
    Sso::Request.new(tenant, "return_path" => "/fr/registrants", "state" => "the-state")
  end
  let(:sso_login) { SsoLogin.start!(user) }
  let!(:code) { described_class.issue!(user: user, sso_request: sso_request, locale: :fr, sso_login: sso_login) }
  let(:record) { described_class.last }

  def redeem(tenant: self.tenant, state: "the-state", session_state: "the-state", code: self.code)
    described_class.redeem(code: code, tenant: tenant, state: state, session_state: session_state)
  end

  it "stores only a digest of the code, for 60 seconds" do
    expect(record.attributes.values.map(&:to_s)).not_to include(code)
    expect(record.code_digest).to eq(Digest::SHA256.hexdigest(code))
    expect(record.expires_at).to be_within(5.seconds).of(60.seconds.from_now)
    expect(record).to have_attributes(user: user, tenant_id: tenant.id, return_path: "/fr/registrants", locale: "fr")
  end

  it "lives in the public schema" do
    expect(described_class.table_name).to eq("public.sso_codes")
  end

  it "is refused once its login has ended" do
    SsoLogin.end!(sso_login.token_digest)

    expect(redeem).to eq(:signed_out)
    expect(record.used_at).to be_nil
  end

  it "can be redeemed" do
    expect(redeem).to eq(record)
    expect(record.used_at).to be_present
  end

  it "locks the row while redeeming it" do
    queries = []
    ActiveSupport::Notifications.subscribed(->(*, payload) { queries << payload[:sql] }, "sql.active_record") { redeem }

    expect(queries.grep(/sso_codes.*FOR UPDATE/)).to be_present
  end

  it "can only be redeemed once" do
    redeem

    expect(redeem).to eq(:used)
  end

  it "expires after 60 seconds" do
    travel(61.seconds) { expect(redeem).to eq(:expired) }
    expect(record.used_at).to be_nil
  end

  it "is refused by another convention" do
    expect(redeem(tenant: FactoryBot.create(:tenant, subdomain: "other"))).to eq(:other_convention)
    expect(record.used_at).to be_nil
  end

  it "is refused with the wrong state" do
    expect(redeem(state: "wrong")).to eq(:wrong_state)
    expect(redeem(state: "wrong", session_state: "wrong")).to eq(:wrong_state)
    expect(redeem(session_state: "wrong")).to eq(:wrong_state)
    expect(record.used_at).to be_nil
  end

  it "is refused without a state" do
    expect(redeem(state: nil)).to eq(:missing_state)
    expect(redeem(session_state: nil)).to eq(:missing_state)
    expect(redeem(state: "", session_state: "")).to eq(:missing_state)
    expect(record.used_at).to be_nil
  end

  it "refuses an unknown or missing code" do
    expect(redeem(code: "unknown")).to eq(:unknown_code)
    expect(redeem(code: nil)).to eq(:unknown_code)
  end

  it "deletes codes older than a day when issuing one" do
    travel(1.day + 2.minutes) do
      described_class.issue!(user: user, sso_request: sso_request, locale: :fr, sso_login: sso_login)
    end

    expect(described_class.count).to eq(1)
    expect(described_class.find_by(code_digest: described_class.digest(code))).to be_nil
  end
end
