# == Schema Information
#
# Table name: registrants
#
#  id                       :integer          not null, primary key
#  first_name               :string
#  middle_initial           :string
#  last_name                :string
#  birthday                 :date
#  gender                   :string
#  created_at               :datetime
#  updated_at               :datetime
#  user_id                  :integer
#  deleted                  :boolean          default(FALSE), not null
#  bib_number               :integer          not null
#  wheel_size_id            :integer
#  age                      :integer
#  ineligible               :boolean          default(FALSE), not null
#  volunteer                :boolean          default(FALSE), not null
#  online_waiver_signature  :string
#  access_code              :string
#  sorted_last_name         :string
#  status                   :string           default("active"), not null
#  registrant_type          :string           default("competitor")
#  rules_accepted           :boolean          default(FALSE), not null
#  online_waiver_acceptance :boolean          default(FALSE), not null
#  medical_certificate      :string
#
# Indexes
#
#  index_registrants_deleted             (deleted)
#  index_registrants_on_bib_number       (bib_number) UNIQUE
#  index_registrants_on_registrant_type  (registrant_type)
#  index_registrants_on_user_id          (user_id)
#

require 'spec_helper'

describe RegistrantsController do
  let!(:event_configuration) { FactoryBot.create(:event_configuration, event_sign_up_closed_date: Date.tomorrow) }

  before do
    @user = FactoryBot.create(:user)
    sign_in @user
  end

  # This should return the minimal set of attributes required to create a valid
  # Registrant. As you add validations to Registrant, be sure to
  # update the return value of this method accordingly.
  def valid_attributes
    {
      first_name: "Robin",
      last_name: "Dunlop",
      pronouns: Registrant::PRONOUNS_HE_HIM,
      gender: "Male",
      user_id: @user.id,
      birthday: Date.new(1982, 1, 19),
      contact_detail_attributes: {
        address: "123 Fake Street",
        city: "Madison",
        state_code: "WI",
        country_residence: "US",
        zip: "12345",
        club: "TCUC",
        club_contact: "Connie",
        volunteer: false,
        emergency_name: "Jane",
        emergency_relationship: "Sig. Oth.",
        emergency_attending: true,
        emergency_primary_phone: "306-222-1212",
        emergency_other_phone: "911",
        responsible_adult_name: "Andy",
        responsible_adult_phone: "312-555-5555"
      },
      organization_membership_attributes: {
        member_number: "12345"
      }
    }
  end

  describe "GET index" do
    context "with a registrant" do
      let!(:registrant) { FactoryBot.create(:competitor, user: @user, first_name: "Robin", last_name: "Dunlop") }

      it "shows all registrants" do
        FactoryBot.create(:registrant) # other user's registrant
        get :index, params: { user_id: @user.id }

        assert_select "legend", text: "Registrations", count: 1

        assert_select "a", text: "##{registrant.bib_number} - Robin Dunlop", count: 1
      end
    end

    context "with registration costs" do
      before do
        FactoryBot.create(:registration_cost, :competitor)
        FactoryBot.create(:registration_cost, :noncompetitor)
      end

      it "shows the price details" do
        get :index, params: { user_id: @user.id }

        assert_select "a", text: "Display Price details"
        assert_select "fieldset.registration_period_block legend", text: "Competitor Registration Cost"
        assert_select "fieldset.registration_period_block legend", text: "Non-Competitor Registration Cost"
      end
    end

    context "without any registrants" do
      it "does not render the registrants list" do
        get :index, params: { user_id: @user.id }

        assert_select "legend", text: "Registrations", count: 0
      end

      it "does not render the amount owing block" do
        get :index, params: { user_id: @user.id }

        assert_select "div", text: /Pay Now/, count: 0
      end
    end

    describe "as the sender of a registration request" do
      describe "when I have been granted additional_access" do
        before do
          @other_reg = FactoryBot.create(:competitor)
          FactoryBot.create(:additional_registrant_access, user: @user, accepted_readonly: true, registrant: @other_reg)
        end

        it "shows the registrant" do
          get :index, params: { user_id: @user.id }

          assert_select "div[contains(?)]", "#{@other_reg.first_name} #{@other_reg.last_name}"
        end
      end
    end
  end

  describe "get all" do
    it "shows all registrants" do
      registrant = FactoryBot.create(:competitor, user: @user)
      other_reg = FactoryBot.create(:registrant)
      get :all
      assert_select "td", registrant.to_s
      assert_select "td", other_reg.to_s
    end
  end

  describe "GET show" do
    it "shows the requested registrant" do
      registrant = FactoryBot.create(:competitor, user: @user)
      get :show, params: { id: registrant.to_param }
      assert_select "h1[contains(?)]", "#{registrant.last_name}, #{registrant.first_name}"
    end

    it "cannot read another user's registrant" do
      registrant = FactoryBot.create(:competitor, user: @user)
      sign_in FactoryBot.create(:user)
      get :show, params: { id: registrant.to_param }
      expect(response).to redirect_to(root_path)
    end

    describe "as an event planner" do
      before do
        sign_in FactoryBot.create(:event_planner)
      end

      it "Can read other users registrant" do
        registrant = FactoryBot.create(:competitor, user: @user)
        get :show, params: { id: registrant.to_param }

        assert_select "h1[contains(?)]", "#{registrant.last_name}, #{registrant.first_name}"
      end
    end

    context "as a usa-enabled membership system" do
      let!(:event_configuration) { FactoryBot.create(:event_configuration, :with_usa) }

      it "can show the page" do
        registrant = FactoryBot.create(:competitor, user: @user)
        get :show, params: { id: registrant.to_param }
        assert_select "h1[contains(?)]", "#{registrant.last_name}, #{registrant.first_name}"
      end
    end
  end

  describe "DELETE destroy" do
    before do
      sign_in @user
    end

    it "destroys the requested registrant" do
      registrant = FactoryBot.create(:competitor, user: @user)
      expect do
        delete :destroy, params: { id: registrant.to_param }
      end.to change(Registrant.active, :count).by(-1)
    end

    it "sets the registrant as 'deleted'" do
      registrant = FactoryBot.create(:competitor, user: @user)
      delete :destroy, params: { id: registrant.to_param }
      registrant.reload
      expect(registrant.deleted).to eq(true)
    end

    it "redirects to the registrants list" do
      registrant = FactoryBot.create(:competitor, user: @user)
      delete :destroy, params: { id: registrant.to_param }
      expect(response).to redirect_to(root_path)
    end

    context "with an incomplete registrant who is missing a required event choice" do
      let!(:registrant) { FactoryBot.create(:competitor, user: @user, status: "events") }
      let(:event) { FactoryBot.create(:event) }

      before do
        FactoryBot.create(:event_choice, event: event, cell_type: "text")
        FactoryBot.create(:registrant_event_sign_up, registrant: registrant, event: event, event_category: event.event_categories.first)
      end

      it "marks the registrant as deleted" do
        expect(registrant.reload).to be_invalid

        delete :destroy, params: { id: registrant.to_param }

        expect(registrant.reload.deleted).to eq(true)
        expect(flash[:notice]).to eq("Registrant deleted")
      end

      it "still runs the callbacks which follow a save" do
        member = FactoryBot.create(:member, registrant: registrant)
        member.update_column(:updated_at, 1.day.ago)

        delete :destroy, params: { id: registrant.to_param }

        expect(member.reload.updated_at).to be > 1.minute.ago
      end
    end

    it "does not delete a registrant who has completed payments" do
      registrant = FactoryBot.create(:competitor, user: @user)
      payment = FactoryBot.create(:payment, completed: true)
      FactoryBot.create(:payment_detail, registrant: registrant, payment: payment)

      delete :destroy, params: { id: registrant.to_param }

      expect(registrant.reload.deleted).to eq(false)
      expect(flash[:alert]).to eq("Error deleting registrant")
    end

    describe "as normal user" do
      before do
        sign_in @user
      end

      it "cannot destroy another user's registrant" do
        registrant = FactoryBot.create(:competitor)
        delete :destroy, params: { id: registrant.to_param }
        expect(response).to redirect_to(root_path)
      end
    end
  end

  describe "PUT refresh_organization_status" do
    before do
      sign_in @user
    end

    let(:registrant) { FactoryBot.create(:competitor, user: @user) }

    it "renders blank page" do
      put :refresh_organization_status, params: { id: registrant.to_param }
      expect(response).to be_successful
    end
  end

  describe "GET results" do
    let(:competition) { FactoryBot.create(:competition, :published, awarded: true) }
    let(:registrant) { FactoryBot.create(:registrant) }

    context "when registrant is an active member of a group" do
      let!(:competitor) do
        comp = FactoryBot.create(:event_competitor, competition: competition)
        FactoryBot.create(:member, competitor: comp)
        FactoryBot.create(:member, competitor: comp)
        FactoryBot.create(:member, competitor: comp)
        comp.update(custom_name: "CUSTOM GROUP") # needs at least 3 members
        FactoryBot.create(:member, competitor: comp, registrant: registrant, alternate: false)
        FactoryBot.create(:result, :overall, competitor: comp)
        comp.reload
      end

      it "shows the results page" do
        get :results, params: { id: registrant.to_param }
        expect(response).to be_successful
      end

      it "includes the result for the active member" do
        get :results, params: { id: registrant.to_param }
        assert_select "td", text: "CUSTOM GROUP", count: 1
      end
    end

    context "when registrant is an alternate member of a group" do
      let!(:competitor) do
        comp = FactoryBot.create(:event_competitor, competition: competition)
        FactoryBot.create(:member, competitor: comp)
        FactoryBot.create(:member, competitor: comp)
        FactoryBot.create(:member, competitor: comp)
        comp.update(custom_name: "CUSTOM GROUP") # needs at least 3 members
        FactoryBot.create(:member, competitor: comp, registrant: registrant, alternate: true)
        FactoryBot.create(:result, :overall, competitor: comp)
        comp.reload
      end

      it "shows the results page" do
        get :results, params: { id: registrant.to_param }
        expect(response).to be_successful
      end

      it "includes the result for the alternate member" do
        get :results, params: { id: registrant.to_param }
        assert_select "td", text: "CUSTOM GROUP", count: 1
      end
    end
  end
end
