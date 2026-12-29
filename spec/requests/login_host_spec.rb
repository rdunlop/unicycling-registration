require "spec_helper"

RSpec.describe "The central login host", type: :request do
  let(:auth_subdomain) { "login" }
  let(:login_host) { "login.localhost.dev" }
  let(:page) { Capybara.string(response.body) }
  let(:tenant) { Tenant.find_by!(subdomain: "testing") }

  # The test environment leaves Apartment's elevator out of the middleware stack,
  # so wrap the app in one which chooses the schema the way the real one does.
  def app
    Apartment::Elevators::Generic.new(
      Rails.application,
      ->(request) { Tenant.find_tenant_by_hostname(request.host).try(:subdomain) || "public" }
    )
  end

  before do
    allow(Rails.configuration).to receive(:auth_subdomain).and_return(auth_subdomain)
  end

  def placeholder
    page.first("#login_host_placeholder", minimum: 0)
  end

  describe "with AUTH_SUBDOMAIN set" do
    before { host! login_host }

    it "serves the placeholder page, with the global layout" do
      get "/sso"

      expect(response).to have_http_status(:ok)
      expect(placeholder).to be_present
      expect(page).to have_title("Unicycling Registration")
    end

    it "serves it from the public schema, and is no translation site" do
      allow(Rails.configuration).to receive(:translations_subdomain).and_return(nil)
      schema = nil
      allow(EventConfiguration).to receive(:singleton).and_wrap_original do |original|
        schema ||= Apartment::Tenant.current
        original.call
      end

      get "/en/sso"

      expect(schema).to eq("public")
      expect(controller.send(:translation_domain?)).to be(false)
    end

    it "stays in the public schema when a tenant claims the host" do
      FactoryBot.create(:tenant_alias, website_alias: login_host, tenant: tenant)
      schema = nil
      allow(EventConfiguration).to receive(:singleton).and_wrap_original do |original|
        schema ||= Apartment::Tenant.current
        original.call
      end

      get "/en/sso"

      expect(placeholder).to be_present
      expect(schema).to eq("public")
    end

    context "when the public schema only enables English" do
      before do
        Apartment::Tenant.switch("public") do
          EventConfiguration.delete_all
          FactoryBot.create(:event_configuration, enabled_locales: ["en"])
        end
      end

      it "speaks a language from the URL" do
        get "/de/sso"

        expect(page).to have_css("#login_host_placeholder [lang='de']", text: I18n.t("language_name", locale: :de))
      end

      it "speaks the browser's language" do
        get "/sso", headers: { "Accept-Language" => "it" }

        expect(page).to have_css("#login_host_placeholder [lang='it']", text: I18n.t("language_name", locale: :it))
      end

      it "offers every language the app supports" do
        get "/en/sso"

        offered = page.all("#login_host_placeholder li a").map { |link| link[:hreflang] }
        expect(offered).to match_array(EventConfiguration.all_available_languages.map(&:to_s))
      end
    end

    it "matches the host when DOMAIN includes a port" do
      allow(Rails.configuration).to receive(:domain).and_return("lvh.me:3000")
      host! "login.lvh.me:3000"

      get "/en/sso"

      expect(placeholder).to be_present
    end

    it "leaves the other pages of the login host as they were" do
      get "/en/welcome/help"

      expect(response).to redirect_to(tenants_path(locale: :en))
    end
  end

  describe "with AUTH_SUBDOMAIN unset" do
    let(:auth_subdomain) { nil }

    before { host! login_host }

    it "has no login host route" do
      get "/en/sso"

      expect(response).to have_http_status(:not_found)
      expect(placeholder).to be_nil
    end

    it "treats the host like any other unknown host" do
      get "/en/welcome/help"

      expect(response).to redirect_to(tenants_path(locale: :en))
    end
  end

  {
    "a convention subdomain" => "testing.localhost.dev",
    "a custom domain" => "register.example.org"
  }.each do |description, hostname|
    describe "on #{description}" do
      before do
        FactoryBot.create(:tenant_alias, website_alias: "register.example.org", tenant: tenant)
        host! hostname
      end

      it "has no login host route" do
        get "/en/sso"

        expect(response).to have_http_status(:not_found)
        expect(placeholder).to be_nil
      end

      it "serves the convention" do
        get "/en/welcome/help"

        expect(response).to have_http_status(:ok)
        expect(Apartment::Tenant.current).to eq("testing")
        expect(controller.instance_variable_get(:@tenant)).to eq(tenant)
      end
    end
  end

  describe "on an unknown host" do
    before { host! "unknown.localhost.dev" }

    it "has no login host route" do
      get "/en/sso"

      expect(response).to have_http_status(:not_found)
      expect(placeholder).to be_nil
    end

    it "asks for a convention, as before" do
      get "/en/welcome/help"

      expect(response).to redirect_to(tenants_path(locale: :en))
    end
  end
end
