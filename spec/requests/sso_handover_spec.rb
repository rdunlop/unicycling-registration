require "spec_helper"

RSpec.describe "Signing in through the central login host", type: :request do
  include Warden::Test::Helpers

  let(:auth_subdomain) { "login" }
  let(:login_host) { "login.localhost.dev" }
  let(:convention_host) { "testing.localhost.dev" }
  let(:tenant) { Tenant.find_by!(subdomain: "testing") }
  let(:user) { FactoryBot.create(:user) }
  let(:page) { Capybara.string(response.body) }

  # The test environment leaves Apartment's elevator out of the middleware stack
  def app
    Apartment::Elevators::Generic.new(
      Rails.application,
      ->(request) { Tenant.find_tenant_by_hostname(request.host).try(:subdomain) || "public" }
    )
  end

  before do
    allow(Rails.configuration).to receive(:auth_subdomain).and_return(auth_subdomain)
    # The factory joins its users to this convention already
    user.user_conventions.destroy_all
    host! convention_host
  end

  after { Warden.test_reset! }

  def signed_in_user
    request.env["warden"].user(:user)
  end

  def location
    URI.parse(response.location)
  end

  def location_params
    Rack::Utils.parse_query(location.query)
  end

  # Starts on the convention and signs in on the login host, stopping before the callback
  def callback_url(return_path: "/welcome/help", locale: "en")
    get "/#{locale}/sso/start", params: { return_path: return_path }
    login_as(user, scope: :user)
    follow_redirect!
    response.location
  end

  describe "starting on a convention" do
    it "sends the visitor to the login host with a signed request" do
      get "/en/sso/start", params: { return_path: "/en/welcome/help" }

      expect(location.host).to eq(login_host)
      expect(location.path).to eq("/en/sso/authorize")
      expect(Sso::Request.verify(location_params["request"])).to have_attributes(
        tenant: tenant, return_path: "/en/welcome/help", state: session[:sso_state], intent: "sign_in", kiosk: false
      )
      expect(Base64.urlsafe_decode64(session[:sso_state]).bytesize).to eq(32)
    end

    it "uses a new state each time" do
      get "/en/sso/start"
      first = session[:sso_state]
      get "/en/sso/start"

      expect(session[:sso_state]).not_to eq(first)
    end

    it "marks the request of a kiosk" do
      allow_any_instance_of(Sso::SessionsController).to receive(:allow_reg_modifications?).and_return(true)

      get "/en/sso/start"

      expect(Sso::Request.verify(location_params["request"]).kiosk).to be(true)
    end

    it "moves to the convention's primary domain first, where the callback will come" do
      FactoryBot.create(:tenant_alias, tenant: tenant, website_alias: "register.example.org", primary_domain: true)

      get "/fr/sso/start", params: { return_path: "/registrants", intent: "sign_up" }

      expect(response).to redirect_to("http://register.example.org/fr/sso/start?intent=sign_up&return_path=%2Fregistrants")
      expect(session[:sso_state]).to be_nil

      follow_redirect!
      expect(location.host).to eq(login_host)
      expect(session[:sso_state]).to be_present
    end
  end

  describe "starting with parameters which are not text" do
    it "ignores them, also while moving to the primary domain" do
      FactoryBot.create(:tenant_alias, tenant: tenant, website_alias: "register.example.org", primary_domain: true)

      get "/en/sso/start", params: { return_path: { a: "b" }, intent: ["c"] }
      follow_redirect!

      expect(Sso::Request.verify(location_params["request"])).to have_attributes(return_path: "/", intent: "sign_in")
    end
  end

  describe "arriving on the login host" do
    def start(**params)
      get "/en/sso/start", params: params
      follow_redirect!
    end

    it "asks a visitor who is not signed in to sign in, keeping the request" do
      start

      expect(response).to redirect_to(new_user_session_path(locale: :en))
      expect(Sso::Request.verify(session[:sso_request]).tenant).to eq(tenant)
      expect(SsoCode.count).to eq(0)
    end

    it "asks a new visitor to sign up" do
      start(intent: "sign_up")

      expect(response).to redirect_to(new_user_registration_path(locale: :en))
    end

    it "sends a signed-in visitor straight back with a code" do
      callback_url

      expect(location.host).to eq(convention_host)
      expect(location.path).to eq("/en/sso/callback")
      expect(SsoCode.last.code_digest).to eq(SsoCode.digest(location_params["code"]))
      expect(session[:sso_request]).to be_nil
    end

    it "takes the callback host from the convention's primary domain" do
      FactoryBot.create(:tenant_alias, tenant: tenant, website_alias: "register.example.org", primary_domain: true)
      host! "register.example.org"

      callback_url

      expect(location.host).to eq("register.example.org")
      follow_redirect!
      expect(signed_in_user).to eq(user)
    end

    it "takes nothing about the callback host from the URL" do
      get "/en/sso/start"
      url = "#{response.location}&redirect_uri=http://evil.com&host=evil.com&tenant_id=0"
      login_as(user, scope: :user)

      get url

      expect(location.host).to eq(convention_host)
    end

    {
      "without a request" => -> { nil },
      "with a forged request" => -> { "forged--0000" },
      "with an expired request" => lambda {
        travel_to(16.minutes.ago) do
          Sso::Request.sign(tenant: Tenant.first, return_path: "/", state: "s", locale: :en, intent: "sign_in", kiosk: false)
        end
      },
      "for a convention which is gone" => -> { Sso::Request.verifier.generate({ "tenant_id" => 0 }) }
    }.each do |description, token|
      it "issues no code #{description}" do
        request_token = instance_exec(&token)
        host! login_host
        login_as(user, scope: :user)

        get "/en/sso/authorize", params: { request: request_token }

        expect(response).to redirect_to(new_user_session_path(locale: :en))
        expect(session[:sso_request]).to be_nil
        expect(SsoCode.count).to eq(0)
      end
    end
  end

  describe "the callback" do
    def expect_refusal
      expect(response).to have_http_status(:forbidden)
      expect(page).to have_css("#sso_failure a[href='/en/sso/start']")
      expect(signed_in_user).to be_nil
      expect(user.user_conventions.reload).to be_empty
    end

    it "signs the user in, joins the convention and goes to a clean URL" do
      get callback_url

      expect(response).to redirect_to("/en/welcome/help")
      expect(signed_in_user).to eq(user)
      expect(session[:sso_state]).to be_nil
      expect(user.user_conventions.reload.map(&:subdomain)).to eq(["testing"])
      expect(flash[:notice]).to eq(I18n.t("application.subdomain.welcome", subdomain: "testing"))
    end

    it "stays signed in on the next page" do
      get callback_url(return_path: "/en/welcome/help")
      follow_redirect!

      expect(signed_in_user).to eq(user)
    end

    it "does not welcome or join a returning user again" do
      FactoryBot.create(:user_convention, user: user, subdomain: "testing")

      get callback_url

      expect(user.user_conventions.reload.count).to eq(1)
      expect(flash[:notice]).to be_nil
    end

    it "keeps the language" do
      get callback_url(locale: "fr")

      expect(response).to redirect_to("/fr/welcome/help")
    end

    it "never returns to another site" do
      get callback_url(return_path: "//evil.com")

      expect(response).to redirect_to("/en")
    end

    it "replaces a different user who was signed in on the convention" do
      url = callback_url
      host! convention_host
      login_as(FactoryBot.create(:user), scope: :user)
      get "/en/welcome/help"

      get url

      expect(signed_in_user).to eq(user)
    end

    it "refuses a used code" do
      url = callback_url
      get url
      logout(:user)
      reset!
      host! convention_host

      get url

      expect(response).to have_http_status(:forbidden)
      expect(signed_in_user).to be_nil
    end

    it "refuses an expired code" do
      url = callback_url

      travel(61.seconds) { get url }

      expect_refusal
    end

    it "refuses a wrong state" do
      url = callback_url

      get url.sub(/state=[^&]+/, "state=wrong")

      expect_refusal
    end

    it "refuses a missing state parameter" do
      url = callback_url

      get url.sub(/&state=[^&]+/, "")

      expect_refusal
    end

    it "refuses a browser whose session holds no state" do
      url = callback_url
      # Somebody else's link, opened in a browser which never started signing in
      reset!
      host! convention_host

      get url

      expect_refusal
    end

    it "refuses a code made for another sign-in in the same browser" do
      url = callback_url
      host! convention_host
      get "/en/sso/start"

      get url

      expect_refusal
    end

    it "refuses a missing or malformed code" do
      get "/en/sso/start"

      get "/en/sso/callback", params: { state: session[:sso_state], code: ["a"] }
      expect_refusal

      get "/en/sso/callback"
      expect_refusal
    end

    it "logs a refusal without the code" do
      url = callback_url
      code = location_params["code"]
      allow(Rails.logger).to receive(:warn)

      travel(61.seconds) { get url }

      expect(Rails.logger).to have_received(:warn).with("[SSO] sign-in code refused: expired, convention: testing")
      expect(Rails.logger).not_to have_received(:warn).with(a_string_including(code))
    end

    context "with a second convention" do
      let!(:other_tenant) do
        FactoryBot.create(:tenant, subdomain: "second").tap { |t| Apartment::Tenant.create(t.subdomain) }
      end
      let(:other_host) { "second.localhost.dev" }

      it "refuses another convention's code" do
        url = callback_url
        state = location_params["state"]
        host! other_host
        get "/en/sso/start"
        # even where the states agree
        SsoCode.update_all(state: session[:sso_state])

        get url.sub(convention_host, other_host).sub(state, session[:sso_state])

        expect(response).to have_http_status(:forbidden)
        expect(signed_in_user).to be_nil
        expect(SsoCode.last.used_at).to be_nil
      end

      it "signs a user of the login host in to it without a form" do
        get callback_url

        host! other_host
        get "/en/sso/start"
        follow_redirect!
        expect(location.host).to eq(other_host)
        follow_redirect!

        expect(signed_in_user).to eq(user)
        expect(user.user_conventions.reload.map(&:subdomain)).to contain_exactly("testing", "second")
      end
    end

    # D828 adds this index and a validation, and may land before or after this
    context "when user_conventions has a unique index" do
      before do
        ActiveRecord::Base.connection.add_index "public.user_conventions", %i[user_id subdomain], unique: true, name: "sso_spec_unique"
      end

      it "joins a new user, and signs in a returning one" do
        get callback_url
        get callback_url

        expect(response).to redirect_to("/en/welcome/help")
        expect(user.user_conventions.reload.count).to eq(1)
      end

      it "copes with another sign-in joining at the same moment" do
        url = callback_url
        FactoryBot.create(:user_convention, user: user, subdomain: "testing")
        # as it was before the other sign-in added its row
        missed = false
        allow_any_instance_of(ActiveRecord::Associations::CollectionProxy).to receive(:exists?).and_return(false)
        allow_any_instance_of(ActiveRecord::Relation).to receive(:find_by).and_wrap_original do |original, *args|
          next original.call(*args) if missed || original.receiver.klass != UserConvention

          missed = true
          nil
        end

        get url

        expect(missed).to be(true)
        expect(response).to redirect_to("/en/welcome/help")
        expect(user.user_conventions.reload.count).to eq(1)
      end
    end

    it "copes with a simultaneous sign-in which a validation stops" do
      url = callback_url
      allow_any_instance_of(ActiveRecord::Associations::CollectionProxy).to receive(:exists?).and_return(false, true)
      allow_any_instance_of(ActiveRecord::Associations::CollectionProxy).to receive(:find_or_create_by!)
        .and_raise(ActiveRecord::RecordInvalid.new(UserConvention.new))

      get url

      expect(response).to redirect_to("/en/welcome/help")
      expect(flash[:notice]).to be_nil
    end
  end

  describe "with AUTH_SUBDOMAIN unset" do
    let(:auth_subdomain) { nil }

    ["/en/sso/start", "/en/sso/callback", "/en/sso/authorize"].each do |path|
      it "has no route for #{path}" do
        [convention_host, login_host].each do |hostname|
          host! hostname

          get path

          expect(response).to have_http_status(:not_found)
        end
      end
    end
  end

  it "has no convention routes on the login host, and no authorize on a convention" do
    get "/en/sso/authorize"
    expect(response).to have_http_status(:not_found)

    host! login_host
    get "/en/sso/start"
    expect(response).to have_http_status(:not_found)
    get "/en/sso/callback"
    expect(response).to have_http_status(:not_found)
  end
end
