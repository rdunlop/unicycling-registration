require "spec_helper"
require "request_helper"

RSpec.describe "Copying people from previous conventions", type: :request do
  let(:user) { FactoryBot.create(:user) }
  let(:other_user) { FactoryBot.create(:user) }

  include_context "basic event configuration"

  before do
    FactoryBot.create(:tenant, subdomain: "other")
    FactoryBot.create(:user_convention, user: user, subdomain: "other")
    Apartment::Tenant.create("other")
    Apartment::Tenant.switch("other") do
      FactoryBot.create(:event_configuration, organization_membership_type: "usa")
      @alice = FactoryBot.create(:competitor, user: user, first_name: "Alice", last_name: "Smith")
      @ben = FactoryBot.create(:competitor, user: user, first_name: "Ben", last_name: "Smith")
      @stranger = FactoryBot.create(:competitor, user: other_user, first_name: "Stan", last_name: "Stranger")
    end
    login(user)
  end

  after { Apartment::Tenant.drop("other") }

  def key(registrant)
    RegistrantCopier.build_key("other", registrant.id)
  end

  def person(registrant, type: "competitor", selected: "1")
    { key: key(registrant), registrant_type: type, selected: selected }
  end

  def copy(*people)
    post "/registrant_copies", params: { registrant_type: "competitor", people: people.each_with_index.to_h { |p, i| [i.to_s, p] } }
  end

  def summary
    follow_redirect!
    Capybara.string(response.body)
  end

  it "lists the people, and says what is copied" do
    get "/registrants/new", params: { registrant_type: "competitor" }

    page = Capybara.string(response.body)
    expect(page).to have_css(".previous_people tbody tr", count: 2, visible: :all)
    expect(page).to have_text("Alice Smith")
    expect(page).not_to have_text("Stan Stranger")
    expect(page).to have_text("Not copied: events")
  end

  it "copies each selected person with the chosen type" do
    expect { copy(person(@alice), person(@ben, type: "noncompetitor")) }.to change(Registrant, :count).by(2)

    expect(user.reload.registrants.order(:first_name).map { |r| [r.first_name, r.registrant_type] })
      .to eq([["Alice", "competitor"], ["Ben", "noncompetitor"]])
    expect(user.registrants.map(&:contact_detail)).to all(be_present)
    page = summary
    expect(page).to have_text("2 people copied")
    expect(page).to have_text("still need to be completed")
  end

  it "skips the people who are not checked" do
    expect { copy(person(@alice), person(@ben, selected: nil)) }.to change(Registrant, :count).by(1)
  end

  it "asks for a selection when nobody is checked" do
    expect { copy(person(@alice, selected: nil)) }.not_to change(Registrant, :count)

    expect(response).to redirect_to("/en/registrants/new?copy_from_previous=true&registrant_type=competitor")
  end

  it "copies the others when one fails, and says which failed" do
    Apartment::Tenant.switch("other") { @alice.update_column(:gender, nil) }

    expect { copy(person(@alice), person(@ben)) }.to change(Registrant, :count).by(1)

    page = summary
    expect(page).to have_text("1 person copied")
    expect(page).to have_text("1 person could not be copied")
    expect(page.find("li", text: "Alice Smith")).to have_text("Gender")
  end

  it "carries on after an unexpected error" do
    allow(Rollbar).to receive(:error)
    allow_any_instance_of(ContactDetail).to receive(:save).and_wrap_original do |save, *args, **options|
      raise "boom" if save.receiver.registrant.first_name == "Alice"

      save.call(*args, **options)
    end

    expect { copy(person(@alice), person(@ben)) }.to change(Registrant, :count).by(1)

    expect(user.reload.registrants.map(&:first_name)).to eq(["Ben"])
    expect(summary).to have_text("1 person could not be copied")
  end

  it "does not copy another user's registrant" do
    expect { copy(person(@stranger), person(@alice)) }.to change(Registrant, :count).by(1)

    expect(user.reload.registrants.map(&:first_name)).to eq(["Alice"])
    page = summary
    expect(page).to have_text("not one of your previous registrants")
    expect(page).not_to have_text("Stranger")
  end

  it "warns when the membership number belongs to another organization" do
    EventConfiguration.singleton.update(organization_membership_type: "french_federation")
    Apartment::Tenant.switch("other") { @alice.create_organization_membership_record.update_columns(manual_member_number: "123") }

    copy(person(@alice))

    expect(user.reload.registrants.first.organization_membership).to be_nil
    expect(summary).to have_text("The membership number was not copied.")
  end

  it "does not accept an unknown registrant type" do
    expect { copy(person(@alice, type: "judge")) }.not_to change(Registrant, :count)
  end

  it "does not copy when registration is closed" do
    RegistrationCost.find_each { |cost| cost.update_columns(start_date: 2.years.ago, end_date: 1.year.ago) }
    EventConfiguration.singleton.update(event_sign_up_closed_date: Date.current - 1.day)

    expect { copy(person(@alice)) }.not_to change(Registrant, :count)

    expect(summary).to have_text("not open")
  end

  it "shows the summary only once" do
    copy(person(@alice))
    summary

    get "/registrant_copies"

    expect(response).to redirect_to("/en/users/#{user.id}/registrants")
  end

  it "requires sign-in" do
    reset!

    expect { copy(person(@alice)) }.not_to change(Registrant, :count)
  end
end
