require "spec_helper"
require "request_helper"

# Errors that only bots cause are kept out of Rollbar.
RSpec.describe "reporting of bot requests", type: :request do
  around do |example|
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = original
  end

  # What Rollbar does with an uncaught exception, without sending anything.
  def rollbar_result(exception)
    result = nil
    Rollbar.with_config(enabled: true, access_token: "test", transmit: false, use_async: false) do
      result = Rollbar.log("error", exception, use_exception_level_filters: true)
    end
    result
  end

  it "ignores IP spoofing errors" do
    error = ActionDispatch::RemoteIp::IpSpoofAttackError.new("IP spoofing attack?!")

    expect(rollbar_result(error)).to eq("ignored")
  end

  it "rejects a direct upload without a CSRF token, without reporting it" do
    allow(Rollbar).to receive(:log)
    blob = { filename: "a.png", byte_size: 1, checksum: "abc", content_type: "image/png" }

    expect do
      post "/rails/active_storage/direct_uploads", params: { blob: blob }, as: :json
    end.not_to change(ActiveStorage::Blob, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(Rollbar).not_to have_received(:log)
  end

  # Most pages only clear the session when the token is missing. A "null" Origin
  # header still raises on them.
  it "still reports InvalidAuthenticityToken from other pages" do
    reported = nil
    allow(Rollbar).to receive(:log) { |_level, error, *| reported = error }

    post "/users/sign_in", headers: { "Origin" => "null" }

    expect(reported).to be_a(ActionController::InvalidAuthenticityToken)
    allow(Rollbar).to receive(:log).and_call_original
    expect(rollbar_result(reported)).not_to eq("ignored")
  end
end
