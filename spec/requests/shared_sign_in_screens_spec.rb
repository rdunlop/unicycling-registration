require "spec_helper"

RSpec.describe "The screens of the shared sign-in", type: :request do
  include Warden::Test::Helpers

  let(:auth_subdomain) { "login" }
  let(:login_host) { "login.localhost.dev" }
  let(:convention_host) { "testing.localhost.dev" }
  let(:tenant) { Tenant.find_by!(subdomain: "testing") }
  let!(:user) { FactoryBot.create(:user, email: "someone@example.com") }
  let(:page) { Capybara.string(response.body) }

  # The test environment leaves Apartment's elevator out of the middleware stack
  def app
    Apartment::Elevators::Generic.new(
      Rails.application,
      ->(request) { Tenant.find_tenant_by_hostname(request.host).try(:subdomain) || "public" }
    )
  end

  before do
    allow(Rails.configuration).to receive_messages(auth_subdomain: auth_subdomain, mail_skip_confirmation: false)
    Rails.cache.clear
    host! convention_host
  end

  after { Warden.test_reset! }

  def memberships
    UserConvention.where(user_id: user.id).map(&:subdomain)
  end

  # A fresh copy, as a request reads it: the factory's user remembers its old memberships
  def sign_in_on_login_host
    host! login_host
    login_as(User.find(user.id), scope: :user)
  end

  # Signs in on the login host, from the convention, and arrives back signed in
  def sign_in_from_convention(intent: nil, return_path: "/welcome/help")
    get "/en/sso/start", params: { intent: intent, return_path: return_path }.compact
    follow_redirect! # to authorize
    follow_redirect! # to the sign-in form
    post "/en/users/sign_in", params: { user: { email: user.email, password: user.password } }
    follow_redirect! while response.redirect?
  end

  context "when the shared sign-in is switched off" do
    let(:auth_subdomain) { nil }

    it "leaves the convention's sign-in page as it was" do
      get "/en/users/sign_in"

      expect(response).to be_successful
      expect(page).to have_css("#top-bar, nav.top-bar")
      expect(page).to have_css("form#new_user input#user_password")
      expect(page).to have_no_css(".auth_info, .auth_screen, .auth_header")
      expect(response.body).not_to include("One sign-in for every convention")
    end

    it "leaves the sign-up page as it was" do
      get "/en/users/sign_up"

      expect(response).to be_successful
      expect(page).to have_css("nav.top-bar")
      expect(page).to have_no_css(".auth_info, .auth_screen, .auth_header")
    end

    it "adds nothing to the header of a signed-in visitor" do
      login_as(user, scope: :user)
      get "/en/welcome/help"

      expect(page).to have_css("nav.top-bar")
      expect(page).to have_no_css(".conventions_menu")
      expect(response.body).not_to include("My conventions")
    end
  end

  describe "the sign-in page" do
    it "names the convention and explains the one sign-in" do
      get "/en/sso/start", params: { return_path: "/welcome/help" }
      follow_redirect!
      follow_redirect!

      name = Apartment::Tenant.switch("testing") { EventConfiguration.singleton.long_name.presence || tenant.description }
      expect(page).to have_css("h1", text: name)
      expect(page).to have_css("details.auth_info[open] h2", text: "One sign-in for every convention")
      expect(page).to have_css("button[type=submit]", text: "Sign in and continue to #{name}")
      expect(page).to have_css("input#user_email[autocomplete=username]")
      expect(page).to have_css("input#user_password[autocomplete=current-password]")
      expect(page).to have_link("Forgot password?")
      expect(page).to have_link("Create an account")
    end

    it "has a plain heading and no way back without a convention" do
      host! login_host

      get "/en/users/sign_in"

      expect(page).to have_css("h1", text: "Sign in to Unicycling Registration")
      expect(page).to have_no_css(".auth_screen__back")
      expect(page).to have_css(".auth_info")
    end

    it "offers the other languages, keeping the page, also after a failed attempt" do
      host! login_host

      post "/en/users/sign_in", params: { user: { email: user.email, password: "wrong" } }

      expect(page).to have_link(I18n.t("language_name", locale: :fr), href: "/fr/users/sign_in", visible: :all)
    end
  end

  describe "the header of a convention's page" do
    before do
      FactoryBot.create(:tenant, subdomain: "unjoined", description: "Not joined")
      EventConfiguration.singleton.update!(long_name: "The Long Convention Name", short_name: "Short 2027")
      login_as(user, scope: :user)
      get "/en/welcome/help"
    end

    it "lists the joined conventions, marking this one" do
      # The menu is closed until clicked
      expect(page).to have_css(".conventions_menu li", count: 1, visible: :all)
      expect(page).to have_css(".conventions_menu li", text: "You are here", visible: :all)
      expect(page).to have_css(".conventions_menu a[href='http://#{convention_host}/en/sso/start?return_path=%2F']", visible: :all)
      expect(page).to have_css(".conventions_menu a[href='http://#{login_host}/en/conventions']", visible: :all)
    end

    it "uses the short names" do
      expect(page).to have_css(".conventions_menu__current[aria-current=true]", text: "Short 2027", visible: :all)
      expect(page).to have_no_css(".conventions_menu", text: "The Long Convention Name", visible: :all)
    end
  end

  describe "My conventions" do
    before { user.user_conventions.destroy_all }

    it "is in the visitor's language" do
      FactoryBot.create(:user_convention, user: user, subdomain: tenant.subdomain)
      sign_in_on_login_host

      get "/fr/conventions"

      expect(page).to have_css("h1", text: "Mes conventions")
      expect(page).to have_css(".auth_header__brand", text: "Inscription monocycle")
      expect(response.body).not_to include("My conventions", "translation_missing")
    end

    it "lists only joined conventions, in the order they were made" do
      later = FactoryBot.create(:tenant, subdomain: "later", description: "Later")
      FactoryBot.create(:tenant, subdomain: "unjoined", description: "Not joined")
      [later, tenant].each { |joined| FactoryBot.create(:user_convention, user: user, subdomain: joined.subdomain) }
      FactoryBot.create(:user_convention, user: user, subdomain: "gone")
      allow_any_instance_of(UserConvention).to receive(:leave_blockers).and_return([])
      allow_any_instance_of(ConventionNamesHelper).to receive(:convention_name) { |_, convention| convention.subdomain }

      sign_in_on_login_host
      get "/en/conventions"

      expect(page.all(".convention_list__name").map(&:text)).to eq(["testing", "later"])
    end

    context "when the user can leave" do
      before do
        # Arrives from the convention's account link, so that the login host remembers it
        sign_in_from_convention(intent: "account")
        user.user_conventions.find_or_create_by!(subdomain: "testing")
        get "/en/conventions"
      end

      it "asks before leaving" do
        expect(request.host).to eq(login_host)
        expect(page).to have_css("form[action='/en/conventions/#{tenant.id}'] input[data-confirm][value='Leave this convention']")
      end

      it "leaves, and does not sign the user back in to the convention" do
        delete "/en/conventions/#{tenant.id}"
        expect(response).to redirect_to(conventions_path(locale: :en))
        follow_redirect!

        expect(request.host).to eq(login_host)
        expect(response).to be_successful
        expect(page).to have_css(".notice_flash", text: "You have left the convention.")
        expect(page).to have_css("#my_conventions", text: "You haven't joined any conventions yet")
        expect(memberships).to be_empty

        # The login host has forgotten the convention, so it goes nowhere near it
        get "/en/sso/continue"
        expect(response).to redirect_to(conventions_path(locale: :en))
        get "/en/users/edit"
        expect(page).to have_no_css("a[href^='http://#{convention_host}']")
        expect(memberships).to be_empty
      end

      it "does not join again at the next sign-in on the login host" do
        delete "/en/conventions/#{tenant.id}"
        delete "/en/users/sign_out"

        post "/en/users/sign_in", params: { user: { email: user.email, password: user.password } }

        expect(response).to redirect_to(conventions_path(locale: :en))
        expect(memberships).to be_empty
      end
    end

    it "shows why a convention can't be left, and refuses" do
      FactoryBot.create(:user_convention, user: user, subdomain: "testing")
      FactoryBot.create(:payment, user: user)
      sign_in_on_login_host

      get "/en/conventions"
      expect(page).to have_css(".convention_list__note", text: "payments")
      expect(page).to have_no_css(".convention_list__leave")

      delete "/en/conventions/#{tenant.id}"
      expect(flash[:alert]).to eq("You cannot leave this convention, because you have: payments.")
      expect(memberships).to eq(["testing"])
    end

    it "only removes the user's own membership" do
      other = FactoryBot.create(:user)
      sign_in_on_login_host

      delete "/en/conventions/#{tenant.id}"

      expect(response).to have_http_status(:not_found)
      expect(UserConvention.where(user_id: other.id)).to exist
    end

    it "requires sign-in to leave" do
      FactoryBot.create(:user_convention, user: user, subdomain: "testing")
      host! login_host

      delete "/en/conventions/#{tenant.id}"

      expect(response).to have_http_status(:redirect)
      expect(memberships).to eq(["testing"])
    end
  end
end
