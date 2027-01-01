require "spec_helper"

RSpec.describe "Sign-in, sign-up and passwords on the central login host", type: :request do
  include Warden::Test::Helpers

  let(:auth_subdomain) { "login" }
  let(:login_host) { "login.localhost.dev" }
  let(:convention_host) { "testing.localhost.dev" }
  let(:tenant) { Tenant.find_by!(subdomain: "testing") }
  let!(:user) { FactoryBot.create(:user, email: "someone@example.com", password: "secret-password", password_confirmation: "secret-password") }
  let(:page) { Capybara.string(response.body) }
  let(:mails) { ActionMailer::Base.deliveries }

  # The test environment leaves Apartment's elevator out of the middleware stack
  def app
    Apartment::Elevators::Generic.new(
      Rails.application,
      ->(request) { Tenant.find_tenant_by_hostname(request.host).try(:subdomain) || "public" }
    )
  end

  before do
    allow(Rails.configuration).to receive_messages(auth_subdomain: auth_subdomain, mail_skip_confirmation: false)
    # The factory joins its users to this convention already
    user.user_conventions.destroy_all
    Rails.cache.clear
    mails.clear
    host! convention_host
  end

  after { Warden.test_reset! }

  def signed_in_user
    request.env["warden"].user(:user)
  end

  def location
    URI.parse(response.location)
  end

  def joined
    UserConvention.where(user_id: User.find_by(email: user.email).id).map(&:subdomain)
  end

  # From the convention's sign-in link to the login host's form
  def arrive_from_convention(intent: nil, locale: "en", return_path: "/welcome/help")
    get "/#{locale}/sso/start", params: { intent: intent, return_path: return_path }.compact
    follow_redirect! # to authorize
    follow_redirect! # to the form
  end

  def sign_in_with(email: user.email, password: "secret-password", locale: "en", **extra)
    post "/#{locale}/users/sign_in", params: { user: { email: email, password: password }.merge(extra) }
  end

  # Follows redirects until the convention has signed the visitor in
  def follow_back_to_convention
    6.times do
      break unless response.redirect?

      follow_redirect!
      break if request.host == convention_host && request.path.end_with?("/sso/callback")
    end
    expect(request.host).to eq(convention_host)
    expect(signed_in_user&.email).to eq(user.email)
    follow_redirect!
  end

  def link_in_last_mail
    body = mails.last.html_part&.body || mails.last.body
    URI.parse(Capybara.string(body.decoded).find("a")[:href])
  end

  def new_browser(hostname)
    reset!
    host! hostname
  end

  # Turns this browser into one of the convention's kiosks
  def enable_kiosk
    key = Apartment::Tenant.switch("testing") { Class.new.include(ApplicationHelper).new.modification_access_key }
    post "/en/permissions/set_acl", params: { access_key: key }
  end

  def volunteer!
    FactoryBot.create(:user, email: "volunteer@example.com", confirmed_at: Time.current).tap { |volunteer| volunteer.add_role(:data_entry_volunteer) }
  end

  describe "signing in" do
    it "takes the visitor back to the convention, signed in" do
      arrive_from_convention
      expect(request.host).to eq(login_host)
      expect(page).to have_css("#sso_context", text: "Signing in to")
      expect(page).to have_css("#sso_context a[href='http://#{convention_host}/en']")
      expect(page).to have_css("input#user_remember_me")

      sign_in_with
      follow_back_to_convention

      expect(request.path).to eq("/en/welcome/help")
    end

    it "never joins the user to \"public\"" do
      arrive_from_convention
      sign_in_with
      expect(joined).to be_empty

      follow_back_to_convention
      expect(joined).to eq(["testing"])
    end

    it "lands on My conventions without a convention, and joins nothing" do
      host! login_host

      sign_in_with

      expect(response).to redirect_to(conventions_path(locale: :en))
      expect(joined).to be_empty
    end

    it "joins nothing when someone already signed in asks for the form again" do
      host! login_host
      login_as(user, scope: :user)

      get "/en/users/sign_in"

      expect(response).to redirect_to(conventions_path(locale: :en))
      expect(joined).to be_empty
    end

    it "still returns to the convention after its request has expired" do
      arrive_from_convention

      travel(16.minutes) do
        sign_in_with
        expect(location.path).to eq("/en/sso/continue")
        follow_back_to_convention
      end

      expect(request.path).to eq("/en/welcome/help")
    end

    it "shows a wrong password on the login host" do
      arrive_from_convention

      sign_in_with(password: "wrong")

      expect(request.host).to eq(login_host)
      expect(response.body).to include("Older accounts can now be accessed")
      expect(page).to have_css("#sso_context")
      expect(page).to have_link(href: new_user_password_path(locale: :en))
    end

    it "keeps the language, also one which the public schema does not enable" do
      arrive_from_convention(locale: "fr")

      expect(request.path).to eq("/fr/users/sign_in")
      sign_in_with(locale: "fr")
      follow_back_to_convention
      expect(request.path).to eq("/fr/welcome/help")
    end

    it "offers no access-code or volunteer link on the login host" do
      volunteer!
      host! login_host

      get "/en/users/sign_in"

      expect(page).to have_no_css("a.access_code_link")
      expect(page).to have_no_css("#sso_context")
    end

    context "with a password from before accounts were shared" do
      let(:old_password) { "from-long-ago" }

      before do
        FactoryBot.create(:user_convention, user: user, subdomain: "testing",
                                            legacy_encrypted_password: Devise::Encryptor.digest(User, old_password))
      end

      it "emails about it when the user came from that convention" do
        arrive_from_convention

        sign_in_with(password: old_password)

        expect(mails.map(&:subject)).to include("User used old password to log in")
        expect(mails.last.body.encoded).to include("testing")
        expect(signed_in_user).to be_nil
      end

      it "looks at all of the user's conventions when there is none" do
        host! login_host

        sign_in_with(password: old_password)

        expect(mails.map(&:subject)).to include("User used old password to log in")
        expect(signed_in_user).to be_nil
      end
    end
  end

  describe "signing up" do
    let(:new_user_params) do
      { user: { email: "new@example.com", password: "another-password", password_confirmation: "another-password" } }
    end

    it "is refused without a convention" do
      host! login_host

      get "/en/users/sign_up"
      expect(page).to have_css("#start_from_convention a[href='/en/users/sign_in']")
      expect(page).to have_no_css("form")

      expect { post "/en/users", params: new_user_params }.not_to change(User, :count)
      expect(response).to have_http_status(:forbidden)
    end

    it "is refused once the convention's request has expired" do
      arrive_from_convention(intent: "sign_up")

      travel(16.minutes) do
        expect { post "/en/users", params: new_user_params }.not_to change(User, :count)
      end
    end

    it "shows which convention the account is made for" do
      arrive_from_convention(intent: "sign_up")

      expect(request.path).to eq("/en/users/sign_up")
      expect(page).to have_css("#sso_context", text: "Creating an account for")
    end

    it "confirms by email, on another device, and returns to the convention" do
      arrive_from_convention(intent: "sign_up", locale: "fr")

      post "/fr/users", params: new_user_params
      expect(response).to redirect_to("/fr/welcome/confirm")
      follow_redirect!
      expect(response).to have_http_status(:ok)

      link = link_in_last_mail
      expect(link.host).to eq(login_host)
      expect(link.path).to eq("/fr/users/confirmation")
      expect(Sso::ConventionParam.find(Rack::Utils.parse_query(link.query)["convention"])).to eq(tenant)

      new_browser(login_host)
      get link.request_uri
      expect(response).to redirect_to("/fr/users/sign_in")
      follow_redirect!
      expect(page).to have_css("#sso_context")

      sign_in_with(email: "new@example.com", password: "another-password", locale: "fr")
      expect(location.path).to eq("/fr/sso/continue")
      follow_redirect!
      expect(response).to redirect_to("http://#{convention_host}/fr/sso/start?return_path=%2F")
      follow_redirect!
      follow_redirect! # authorize
      follow_redirect! # callback

      expect(signed_in_user.email).to eq("new@example.com")
      expect(UserConvention.where(user_id: signed_in_user.id).map(&:subdomain)).to eq(["testing"])
    end

    it "continues with the convention's request when confirmed in the same browser" do
      arrive_from_convention(intent: "sign_up")
      post "/en/users", params: new_user_params

      get link_in_last_mail.request_uri
      sign_in_with(email: "new@example.com", password: "another-password")

      expect(location.path).to eq("/en/sso/authorize")
    end

    it "cannot be confirmed by the visitor's own parameters" do
      arrive_from_convention(intent: "sign_up")

      post "/en/users", params: { user: new_user_params[:user].merge(confirmed_at: Time.current.to_s) }

      expect(User.find_by!(email: "new@example.com")).not_to be_confirmed
    end

    it "skips the confirmation on a convention's kiosk" do
      enable_kiosk
      arrive_from_convention(intent: "sign_up")

      post "/en/users", params: new_user_params
      new_user = User.find_by!(email: "new@example.com")
      expect(new_user).to be_confirmed
      expect(location.path).to eq("/en/sso/authorize")
      follow_redirect!
      follow_redirect!

      expect(signed_in_user).to eq(new_user)
      expect(UserConvention.where(user_id: new_user.id).map(&:subdomain)).to eq(["testing"])
    end

    it "sends an existing email address to sign in, filled in" do
      arrive_from_convention(intent: "sign_up")

      post "/en/users", params: { user: new_user_params[:user].merge(email: user.email) }

      expect(response).to redirect_to(new_user_session_path(locale: :en, user: { email: user.email }))
      follow_redirect!
      expect(page).to have_field("user_email", with: user.email)
    end
  end

  describe "resetting a password" do
    def request_reset(locale: "en")
      post "/#{locale}/users/password", params: { user: { email: user.email } }
    end

    def choose_new_password(link, locale: "en")
      token = Rack::Utils.parse_query(link.query)["reset_password_token"]
      put "/#{locale}/users/password", params: {
        user: { reset_password_token: token, password: "brand-new-password", password_confirmation: "brand-new-password" }
      }
    end

    it "keeps the convention and language in the email, and returns there from another device" do
      arrive_from_convention(locale: "fr")
      request_reset(locale: "fr")

      link = link_in_last_mail
      expect(link.host).to eq(login_host)
      expect(link.path).to eq("/fr/users/password/edit")

      new_browser(login_host)
      get link.request_uri
      expect(response).to have_http_status(:ok)
      choose_new_password(link, locale: "fr")
      expect(location.path).to eq("/fr/sso/continue")
      follow_redirect!
      follow_redirect! # convention's sso/start
      follow_redirect! # authorize
      follow_redirect! # callback

      expect(request.host).to eq(convention_host)
      expect(signed_in_user).to eq(user)
      expect(joined).to eq(["testing"])
    end

    it "goes to My conventions without a convention" do
      host! login_host
      request_reset

      link = link_in_last_mail
      expect(Rack::Utils.parse_query(link.query)).not_to have_key("convention")
      get link.request_uri
      choose_new_password(link)

      expect(response).to redirect_to(conventions_path(locale: :en))
      expect(joined).to be_empty
    end

    it "ignores a convention which was not signed" do
      host! login_host
      request_reset
      link = link_in_last_mail

      get "#{link.request_uri}&convention=#{tenant.id}"
      choose_new_password(link)

      expect(response).to redirect_to(conventions_path(locale: :en))
    end

    it "links to the login host when a convention sends it outside of a request" do
      Apartment::Tenant.switch("testing") { user.send_reset_password_instructions }

      link = link_in_last_mail
      expect(link.host).to eq(login_host)
      expect(Sso::ConventionParam.find(Rack::Utils.parse_query(link.query)["convention"])).to eq(tenant)
    end
  end

  describe "account settings" do
    it "opens on the login host, with a way back to the page of the convention" do
      login_as(user, scope: :user)
      get "/en/users/edit", headers: { "Referer" => "http://#{convention_host}/en/welcome/help" }
      expect(response).to redirect_to("/en/sso/start?intent=account&return_path=%2Fen%2Fwelcome%2Fhelp")
      follow_redirect!
      follow_redirect! # authorize
      follow_redirect! # sign in, or straight to the settings
      sign_in_with if request.path.end_with?("sign_in")
      follow_redirect! while response.redirect?

      expect(request.host).to eq(login_host)
      expect(request.path).to eq("/en/users/edit")
      expect(page).to have_link(href: "http://#{convention_host}/en/welcome/help")
      expect(page).to have_link(href: "http://#{convention_host}#{new_admin_upgrade_path(locale: :en)}")
      expect(SsoCode.count).to eq(0)

      put "/en/users", params: { user: { name: "New Name", current_password: "secret-password" } }
      expect(response).to redirect_to("/en/users/edit")
      expect(user.reload.name).to eq("New Name")
    end

    it "lists the user's roles of that convention" do
      user.add_role(:music_dj)
      host! login_host
      login_as(user, scope: :user)
      token = Sso::Request.sign(tenant: tenant, return_path: "/", state: "s", locale: :en, intent: "account", kiosk: false)

      get "/en/sso/authorize", params: { request: token }
      follow_redirect!

      expect(response.body).to include(I18n.t("devise.registrations.edit.current_permissions"))
    end
  end

  describe "My conventions" do
    let(:second) { FactoryBot.create(:tenant, subdomain: "second").tap { |t| Apartment::Tenant.create(t.subdomain) } }
    let(:never_joined) { FactoryBot.create(:tenant, subdomain: "stranger", description: "Not yours") }

    before { host! login_host }

    it "requires signing in" do
      get "/en/conventions"

      expect(response).to redirect_to("http://#{login_host}/en/users/sign_in")
    end

    it "lists only the joined conventions which still exist, oldest first" do
      never_joined
      [second.subdomain, "testing", "long-gone"].each do |subdomain|
        FactoryBot.create(:user_convention, user: user, subdomain: subdomain)
      end
      login_as(User.find(user.id), scope: :user)

      get "/en/conventions"

      expect(page.all("#my_conventions li a").map { |a| a[:href] }).to eq(
        ["testing", "second"].map { |s| "http://#{s}.localhost.dev/en/sso/start?return_path=%2F" }
      )
    end

    it "arrives signed in from its links" do
      FactoryBot.create(:user_convention, user: user, subdomain: "testing")
      sign_in_with
      follow_redirect!

      get page.first("#my_conventions li a")[:href]
      follow_redirect!
      follow_redirect!

      expect(request.host).to eq(convention_host)
      expect(signed_in_user).to eq(user)
    end

    it "explains an empty list" do
      login_as(user, scope: :user)

      get "/en/conventions"

      expect(page).to have_css("#my_conventions p", text: "You haven't joined any conventions yet")
    end
  end

  describe "on a convention" do
    it "stays on the convention until the visitor chooses to sign in" do
      get "/en/users/sign_in"

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("#sign_in_on_login_host[href='/en/sso/start']", text: "Log in to Unicycling Registration")
      expect(page).to have_no_field("user_password")
      expect(page).to have_no_css(".access_code_link")
    end

    ["/", "/en", "/?source=newsletter"].each do |front_page|
      it "shows the convention's own sign-in page to a visitor of #{front_page}" do
        get front_page
        follow_redirect!

        expect(response).to have_http_status(:ok)
        expect(request.host).to eq(convention_host)
        expect(request.path).to eq("/en/users/sign_in")
        expect(page).to have_css("#sign_in_on_login_host")
      end
    end

    it "is where the way back from the login host leads, also from a protected page" do
      arrive_from_convention(return_path: "/en/users/#{user.id}/registrants")
      get page.find(".auth_screen__back a")[:href]
      follow_redirect!

      expect(response).to have_http_status(:ok)
      expect(request.host).to eq(convention_host)
      expect(Capybara.string(response.body)).to have_css("#sign_in_on_login_host")
    end

    it "signs in from there, and ends on the convention" do
      get "/"
      follow_redirect!
      get page.find("#sign_in_on_login_host")[:href]
      follow_redirect!
      follow_redirect!
      sign_in_with
      follow_back_to_convention

      expect(request.host).to eq(convention_host)
    end

    it "sends a protected page there at once, and returns to it" do
      volunteer!
      get "/en/users/#{user.id}/registrants"
      follow_redirect!

      expect(location.path).to eq("/en/sso/start")
      expect(Rack::Utils.parse_query(location.query)["return_path"]).to eq("/en/users/#{user.id}/registrants")
    end

    it "keeps the page for the volunteer link, with a button to sign in" do
      volunteer!

      get "/en/users/sign_in"

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("a.access_code_link[href='/en/permissions/volunteer']")
      expect(page).to have_css("#sign_in_on_login_host[href='/en/sso/start']")
      expect(page).to have_no_field("user_password")
    end

    it "keeps the page for the access-code link of a kiosk" do
      enable_kiosk

      get "/en/users/sign_in"

      expect(page).to have_css("a.access_code_link[href='/en/permissions/code']")
      expect(page).to have_css("#sign_in_on_login_host")
    end

    it "still signs volunteers in with their own form" do
      volunteer = volunteer!

      post "/en/users/sign_in", params: { user: { email: volunteer.email, password: "something" } }

      expect(signed_in_user).to eq(volunteer)
      expect(UserConvention.where(user_id: volunteer.id).map(&:subdomain)).to include("testing")
    end

    it "shows a volunteer's wrong password on the volunteer page" do
      volunteer = volunteer!

      post "/en/users/sign_in", params: { user: { email: volunteer.email, password: "wrong" } }

      expect(page).to have_css("h1", text: "Volunteer Login")
      expect(response.body).to include("Older accounts can now be accessed")
    end

    it "sends sign-up to the login host, and creates no account itself" do
      get "/en/users/sign_up"
      expect(response).to redirect_to("/en/sso/start?intent=sign_up")

      params = { user: { email: "new@example.com", password: "another-password", password_confirmation: "another-password" } }
      expect { post "/en/users", params: params }.not_to change(User, :count)
      expect(response).to redirect_to("/en/sso/start?intent=sign_up")
    end

    {
      "/fr/users/password/edit?reset_password_token=abc" => ["/fr/users/password/edit", { "reset_password_token" => "abc" }],
      "/fr/users/password/new" => ["/fr/users/password/new", {}],
      "/fr/users/confirmation?confirmation_token=abc" => ["/fr/users/confirmation", { "confirmation_token" => "abc" }],
      "/fr/users/confirmation/new" => ["/fr/users/confirmation/new", {}]
    }.each do |old_link, (path, query)|
      it "moves the old link #{old_link} to the login host, with the convention" do
        get old_link

        expect(location.host).to eq(login_host)
        expect(location.path).to eq(path)
        moved = Rack::Utils.parse_query(location.query)
        expect(Sso::ConventionParam.find(moved.delete("convention"))).to eq(tenant)
        expect(moved).to eq(query)
      end
    end
  end

  describe "with AUTH_SUBDOMAIN unset" do
    let(:auth_subdomain) { nil }

    it "signs in on the convention, as before" do
      get "/en/users/sign_in"
      expect(page).to have_field("user_password")

      sign_in_with

      expect(signed_in_user).to eq(user)
      expect(joined).to eq(["testing"])
      expect(flash[:notice]).to be_present
    end

    it "serves the sign-up and password forms on the convention" do
      ["/en/users/sign_up", "/en/users/password/new", "/en/users/confirmation/new"].each do |path|
        get path

        expect(response).to have_http_status(:ok)
        expect(page).to have_field("user_email")
      end
    end

    it "links emails to the convention, without naming it" do
      post "/en/users/password", params: { user: { email: user.email } }

      link = link_in_last_mail
      expect(link.host).to eq(convention_host)
      expect(Rack::Utils.parse_query(link.query).keys).to eq(["reset_password_token"])
    end

    it "keeps the account settings on the convention" do
      login_as(user, scope: :user)

      get "/en/users/edit"

      expect(response).to have_http_status(:ok)
      expect(page).to have_link(href: new_admin_upgrade_path(locale: :en))
    end

    it "has no My conventions page" do
      host! login_host

      get "/en/conventions"

      expect(response).to have_http_status(:not_found)
    end
  end
end
