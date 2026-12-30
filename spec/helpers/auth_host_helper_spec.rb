require "spec_helper"

describe AuthHostHelper do
  before do
    allow(Rails.configuration).to receive(:auth_subdomain).and_return(auth_subdomain)
  end

  context "with an auth subdomain" do
    let(:auth_subdomain) { "login" }

    it "is that subdomain of the app's domain" do
      expect(helper.auth_host).to eq("login.localhost.dev")
    end
  end

  context "without an auth subdomain" do
    let(:auth_subdomain) { nil }

    it "is nil" do
      expect(helper.auth_host).to be_nil
    end
  end
end
