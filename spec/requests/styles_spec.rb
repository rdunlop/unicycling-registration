require "spec_helper"
require "request_helper"

RSpec.describe "/styles", type: :request do
  let(:user) { FactoryBot.create(:user) }

  before { login(user) }

  describe "the index page" do
    before { get "/styles" }

    let(:page) { Capybara.string(response.body) }

    it "renders" do
      expect(response).to be_successful
    end

    it "shows the pieces of the shared sign-in" do
      expect(page).to have_css("#sign-in details.auth_info")
      expect(page).to have_css("#my-conventions .convention_list__leave")
      expect(page).to have_css("#my-conventions .convention_list__note")
      expect(page).to have_css("#my-conventions .conventions_menu", text: "You are here")
    end

    it "has a section for every link in its list" do
      anchors = page.all(".styles_contents a").map { |link| link[:href].delete_prefix("#") }

      expect(anchors).to include("sortable-tables", "editor")
      anchors.each do |anchor|
        expect(page).to have_css("[id='#{anchor}']", count: 1, visible: :all)
      end
    end

    it "does not let the examples repeat an element id" do
      ids = page.all("[id]", visible: :all).map { |element| element[:id] }
      example_ids = page.all(".styles_example [id]", visible: :all).map { |element| element[:id] }

      expect(example_ids.select { |id| ids.count(id) > 1 }).to be_empty
    end
  end

  it "renders the pages the examples open" do
    get "/styles/popup"
    expect(response).to be_successful

    get "/styles/auto_focus"
    expect(response).to be_successful
  end

  describe "the example endpoint" do
    it "sends forms back to the page without saving anything" do
      expect { delete "/styles/demo" }.not_to change(User, :count)

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to("/styles?locale=en")
    end

    it "answers a remote link with a script" do
      post "/styles/demo?flash=green", xhr: true, headers: { "Accept" => "text/javascript" }

      expect(response.body).to include('flashHighlight($("#styles_flash_target"), "green")')
    end

    it "answers drag and drop with an empty success" do
      post "/styles/demo", xhr: true, headers: { "Accept" => "application/json" }

      expect(response).to be_successful
      expect(response.body).to be_empty
    end
  end

  it "requires sign-in" do
    reset!
    get "/styles"

    expect(response).to have_http_status(:redirect)
  end
end
