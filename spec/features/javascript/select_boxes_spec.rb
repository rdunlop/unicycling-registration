require 'spec_helper'

describe 'Select boxes', :js do
  let(:user) { FactoryBot.create(:super_admin_user) }
  let!(:alice) { FactoryBot.create(:user, name: 'Alice Anderson') }
  let!(:bob) { FactoryBot.create(:user, name: 'Bob Brown') }

  include_context 'basic event configuration'

  before do
    login_as user
    visit permissions_path(locale: :en)
    wait_for_page_scripts
  end

  it 'can be searched' do
    find('select#user_id + .select2-container .select2-selection').click
    find('.select2-container--open .select2-search__field').set('Alice')

    expect(page).to have_css('.select2-results__option', text: 'Alice Anderson')
    expect(page).not_to have_css('.select2-results__option', text: 'Bob Brown')

    find('.select2-results__option', text: 'Alice Anderson').click

    expect(find('#user_id', visible: :all).value).to eq(alice.id.to_s)
  end

  it 'can take more than one value' do
    [alice, bob].each do |person|
      find('select#users_id + .select2-container').click
      find('.select2-results__option', text: person.name).click
    end

    expect(page).to have_css('.select2-selection__choice', count: 2)
    expect(find('#users_id', visible: :all).value).to contain_exactly(alice.id.to_s, bob.id.to_s)
  end
end
