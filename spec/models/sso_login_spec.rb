require "spec_helper"

RSpec.describe SsoLogin do
  let(:user) { FactoryBot.create(:user) }
  let!(:login) { described_class.start!(user) }

  it "lives in the public schema" do
    expect(described_class.table_name).to eq("public.sso_logins")
  end

  it "is live until it is ended" do
    expect(described_class.live?(login.token_digest)).to be(true)

    described_class.end!(login.token_digest)

    expect(described_class.live?(login.token_digest)).to be(false)
    expect(login.reload).to be_ended
  end

  it "ends only the one login" do
    other = described_class.start!(user)

    described_class.end!(login.token_digest)

    expect(other.reload).not_to be_ended
  end

  it "keeps the first time it was ended" do
    described_class.end!(login.token_digest)
    ended_at = login.reload.ended_at

    travel(1.hour) { described_class.end!(login.token_digest) }

    expect(login.reload.ended_at).to eq(ended_at)
  end

  it "cleans up old logins, which then count as ended" do
    travel(described_class::KEEP_FOR + 1.day) { described_class.start!(user) }

    expect(described_class.live?(login.token_digest)).to be(false)
    expect(described_class.count).to eq(1)
  end
end
