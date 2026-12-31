require "spec_helper"

RSpec.describe "Signing out with the central login host", type: :request do
  let(:auth_subdomain) { "login" }
  let(:login_host) { "login.localhost.dev" }
  let(:convention_host) { "testing.localhost.dev" }
  let(:second_host) { "second.localhost.dev" }
  let(:tenant) { Tenant.find_by!(subdomain: "testing") }
  let(:password) { "secret-password" }
  let!(:user) { FactoryBot.create(:user, password: password, password_confirmation: password) }
  # Each has its own cookies, as two devices do
  let(:laptop) { new_browser }
  let(:phone) { new_browser }

  # The test environment leaves Apartment's elevator out of the middleware stack
  def app
    Apartment::Elevators::Generic.new(
      Rails.application,
      ->(request) { Tenant.find_tenant_by_hostname(request.host).try(:subdomain) || "public" }
    )
  end

  before do
    allow(Rails.configuration).to receive_messages(auth_subdomain: auth_subdomain, mail_skip_confirmation: false)
    Apartment::Tenant.create(FactoryBot.create(:tenant, subdomain: "second").subdomain)
    Rails.cache.clear
  end

  def new_browser
    ActionDispatch::Integration::Session.new(app)
  end

  def get_from(browser, host, path, **options)
    browser.host!(host)
    browser.get(path, **options)
  end

  def follow(browser)
    browser.follow_redirect! while browser.response.redirect?
  end

  def signed_in_user(browser)
    browser.request.env["warden"].user(:user)
  end

  # From the convention's sign-in link, through the login host's form if it shows one
  def sign_in(browser, host: convention_host, remember_me: false)
    get_from(browser, host, "/en/sso/start", params: { return_path: "/en/welcome/help" })
    browser.follow_redirect! # to authorize
    browser.follow_redirect! # to the form, or straight back to the convention
    if browser.request.path.end_with?("/users/sign_in")
      browser.post "/en/users/sign_in", params: { user: { email: user.email, password: password, remember_me: remember_me ? "1" : "0" } }
    end
    follow(browser)
    expect(browser.request.host).to eq(host)
    expect(signed_in_user(browser)).to eq(user)
  end

  # A page which shows who, if anyone, is signed in
  def signed_in_on?(browser, host)
    get_from(browser, host, host == login_host ? "/en/conventions" : "/en/welcome/help")
    signed_in_user(browser).present?
  end

  # The browser forgets every session cookie, as when it is restarted
  def restart(browser)
    browser.cookies.instance_variable_get(:@cookies).reject! { |cookie| cookie.name == "_workspace_session" }
  end

  def sign_out(browser, host: convention_host)
    browser.host!(host)
    browser.delete "/en/users/sign_out"
  end

  describe "on a convention" do
    before do
      sign_in(laptop)
      sign_in(laptop, host: second_host)
    end

    it "goes on to the login host, and comes back to the convention" do
      sign_out(laptop)

      location = URI.parse(laptop.response.location)
      expect(location.host).to eq(login_host)
      expect(location.path).to eq("/en/sso/sign_out")

      laptop.follow_redirect!
      expect(laptop.response.location).to eq("#{tenant.base_url}/en/")
    end

    it "signs out of the login host and every convention of this browser" do
      sign_out(laptop)
      follow(laptop)

      expect(signed_in_on?(laptop, convention_host)).to be(false)
      expect(signed_in_on?(laptop, login_host)).to be(false)
      expect(signed_in_on?(laptop, second_host)).to be(false)
    end

    it "ends the other conventions even if the browser never reaches the login host" do
      sign_out(laptop)

      expect(signed_in_on?(laptop, second_host)).to be(false)
      expect(signed_in_on?(laptop, login_host)).to be(false)
    end

    it "sends a page which needs a sign-in back to the login host's form" do
      sign_out(laptop)
      follow(laptop)

      get_from(laptop, second_host, "/en/users/#{user.id}/registrants")
      follow(laptop)

      expect(laptop.request.host).to eq(login_host)
      expect(laptop.request.path).to eq("/en/users/sign_in")
    end
  end

  it "signs out of every convention from the login host" do
    sign_in(laptop)

    sign_out(laptop, host: login_host)

    expect(laptop.response.location).to eq("http://#{login_host}/en/users/sign_in")
    expect(signed_in_on?(laptop, convention_host)).to be(false)
  end

  [false, true].each do |remember_me|
    it "leaves another browser signed in#{', also with Keep me signed in' if remember_me}" do
      sign_in(laptop, remember_me: remember_me)
      sign_in(phone, remember_me: remember_me)
      sign_in(phone, host: second_host)

      sign_out(laptop)
      follow(laptop)

      expect(signed_in_on?(phone, convention_host)).to be(true)
      expect(signed_in_on?(phone, second_host)).to be(true)
      expect(signed_in_on?(phone, login_host)).to be(true)

      restart(phone)
      expect(signed_in_on?(phone, login_host)).to be(remember_me)
    end
  end

  it "removes the remember-me cookie of the browser which signed out" do
    sign_in(laptop, remember_me: true)
    restart(laptop)
    sign_in(laptop)

    sign_out(laptop)
    follow(laptop)

    restart(laptop)
    expect(signed_in_on?(laptop, login_host)).to be(false)
  end

  it "gives a remembered sign-in a login of its own, which signing out ends" do
    sign_in(laptop, remember_me: true)
    restart(laptop)
    sign_in(laptop, host: second_host)
    sign_in(laptop)
    expect(SsoLogin.where(user_id: user.id).count).to eq(2)

    sign_out(laptop, host: second_host)
    follow(laptop)

    expect(signed_in_on?(laptop, login_host)).to be(false)
    expect(signed_in_on?(laptop, convention_host)).to be(false)
    expect(SsoLogin.where(user_id: user.id).order(:id).last).to be_ended
  end

  describe "changing the password" do
    before do
      sign_in(laptop, remember_me: true)
      sign_in(phone, remember_me: true)
    end

    def expect_signed_out(browser)
      expect(signed_in_on?(browser, convention_host)).to be(false)
      expect(signed_in_on?(browser, login_host)).to be(false)
      restart(browser)
      expect(signed_in_on?(browser, login_host)).to be(false)
    end

    it "ends both browsers, after a reset" do
      token = user.send_reset_password_instructions
      tablet = new_browser
      tablet.host!(login_host)
      tablet.put "/en/users/password", params: { user: { reset_password_token: token, password: "another-password", password_confirmation: "another-password" } }

      expect_signed_out(laptop)
      expect_signed_out(phone)
    end

    it "ends the other browser, from the account settings" do
      laptop.host!(login_host)
      laptop.put "/en/users", params: { user: { password: "another-password", password_confirmation: "another-password", current_password: password } }

      expect_signed_out(phone)
      expect(signed_in_on?(laptop, convention_host)).to be(false)
      expect(signed_in_on?(laptop, login_host)).to be(true)
    end
  end

  describe "a link to the login host's sign-out" do
    before { sign_in(laptop) }

    it "asks first when it is not signed" do
      get_from(laptop, login_host, "/en/sso/sign_out", params: { request: "made-up" })

      expect(laptop.response.body).to include("Sign out", user.email)
      expect(laptop.response.body).not_to include("everywhere")
      expect(signed_in_user(laptop)).to eq(user)
    end

    it "asks first when it was signed for someone else" do
      request = Sso::SignOutRequest.sign(tenant: tenant, user: FactoryBot.create(:user))

      get_from(laptop, login_host, "/en/sso/sign_out", params: { request: request })

      expect(signed_in_user(laptop)).to eq(user)
      expect(signed_in_on?(laptop, convention_host)).to be(true)
    end

    it "asks first once it has expired" do
      request = Sso::SignOutRequest.sign(tenant: tenant, user: user)

      travel(Sso::SignOutRequest::LIFETIME + 1.second) do
        get_from(laptop, login_host, "/en/sso/sign_out", params: { request: request })
      end

      expect(signed_in_user(laptop)).to eq(user)
    end
  end

  it "leaves alone a session which did not come from the login host" do
    UserConvention.find_or_create_by!(user_id: user.id, subdomain: "testing")
    laptop.host!(convention_host)
    laptop.post "/en/users/sign_in", params: { user: { email: user.email, password: password } }

    expect(SsoLogin.count).to eq(0)
    expect(signed_in_on?(laptop, convention_host)).to be(true)
  end

  context "with AUTH_SUBDOMAIN unset" do
    let(:auth_subdomain) { nil }

    before do
      [laptop, phone].each do |browser|
        browser.host!(convention_host)
        browser.post "/en/users/sign_in", params: { user: { email: user.email, password: password, remember_me: "1" } }
      end
    end

    it "signs out on the convention only, and records no login" do
      sign_out(laptop)

      expect(laptop.response.location).to eq("http://#{convention_host}/?locale=en")
      expect(SsoLogin.count).to eq(0)
    end

    it "forgets remembered browsers on sign-out, as before" do
      sign_out(laptop)

      expect(user.reload.remember_created_at).to be_nil
    end
  end
end
