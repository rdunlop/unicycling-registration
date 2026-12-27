require "spec_helper"
require "request_helper"

RSpec.describe "Returning to a page after sign-in", type: :request do
  let(:user) { FactoryBot.create(:user) }

  it "returns the visitor to the URL they asked for" do
    get "/?source=newsletter"
    expect(response).to redirect_to(new_user_session_path(locale: :en))

    login(user)

    expect(response).to redirect_to("/?source=newsletter")
  end

  context "with a very long URL" do
    let(:long_url) { "/?#{Array.new(500) { |i| "p#{i}=#{i}" }.join('&')}" }

    it "redirects to sign-in without overflowing the session cookie" do
      get long_url

      expect(response).to redirect_to(new_user_session_path(locale: :en))
      expect(session[:user_return_to]).to be_nil
    end
  end

  # "&" takes the most room once the session is serialized
  it "fits the longest URL it keeps into the session cookie" do
    longest_url = "/?".ljust(LimitReturnToSize::MAX_BYTESIZE, "&")

    get longest_url

    expect(session[:user_return_to]).to eq(longest_url)
  end
end
