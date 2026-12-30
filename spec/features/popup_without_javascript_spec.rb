require 'spec_helper'

describe 'A pop-up window link, without JavaScript' do
  let(:user) { FactoryBot.create(:user) }

  include_context 'basic event configuration'

  before { login_as user }

  it "opens the link's page" do
    visit styles_path(locale: :en)
    click_link "What's the difference?"

    expect(page).to have_text('Pop-up contents')
  end
end
