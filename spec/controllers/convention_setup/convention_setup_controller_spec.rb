require 'spec_helper'

describe ConventionSetup::ConventionSetupController do
  before do
    user = FactoryBot.create(:super_admin_user)
    sign_in user
  end

  describe "GET index" do
    it "renders" do
      get :index
      expect(response).to be_successful
    end
  end

  describe "GET costs" do
    it "renders" do
      get :costs
      expect(response).to be_successful
    end

    it "shows the registration costs, with dates in nice formats" do
      FactoryBot.create(:registration_cost, :competitor,
                        start_date: Date.new(2012, 1, 10),
                        end_date: Date.new(2012, 2, 11))
      FactoryBot.create(:registration_cost, :noncompetitor)

      get :costs

      assert_select "fieldset.registration_period_block legend", text: "Competitor Registration Cost"
      assert_select "fieldset.registration_period_block legend", text: "Non-Competitor Registration Cost"
      assert_match(/Jan 10, 2012/, response.body)
      assert_match(/Feb 11, 2012/, response.body)
    end
  end
end
