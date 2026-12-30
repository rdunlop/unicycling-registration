require "spec_helper"
require "request_helper"

RSpec.describe "Leaving a convention", type: :request do
  let(:user) { FactoryBot.create(:user) }
  let(:user_conventions) { UserConvention.where(user_id: user.id) }

  before { login(user) }

  describe "the account page" do
    it "offers to leave, after confirmation" do
      get edit_user_registration_path(locale: :en)

      expect(response.body).to include("data-confirm=\"Are you sure you want to leave")
      expect(response.body).to include(user_convention_path(locale: :en))
    end

    it "shows the reason instead when the user can't leave" do
      FactoryBot.create(:payment, user: user)

      get edit_user_registration_path(locale: :en)

      expect(response.body).to include("<li>payments</li>")
      expect(response.body).not_to include(user_convention_path(locale: :en))
    end
  end

  it "removes only the user's record for this convention, and signs them out" do
    other_convention = FactoryBot.create(:user_convention, user: user, subdomain: "other")
    other_user = FactoryBot.create(:user)

    expect do
      delete user_convention_path(locale: :en)
    end.to change(UserConvention, :count).by(-1)

    expect(user_conventions).to eq([other_convention])
    expect(UserConvention.where(user_id: other_user.id).count).to eq(1)
    expect(User.find(user.id)).to eq(user)
    expect(response).to redirect_to(new_user_session_path(locale: :en))

    get edit_user_registration_path(locale: :en)
    expect(response).to redirect_to(new_user_session_path(locale: :en))
  end

  it "keeps the user signed in when the record can't be removed" do
    allow_any_instance_of(UserConvention).to receive(:destroy).and_return(false)

    expect do
      delete user_convention_path(locale: :en)
    end.not_to change(UserConvention, :count)

    expect(response).to redirect_to(edit_user_registration_path(locale: :en))
    expect(flash[:alert]).to eq("You could not be removed from this convention. Please try again.")
    expect(flash[:notice]).not_to eq("You have left the convention.")

    get edit_user_registration_path(locale: :en)
    expect(response).to be_successful
  end

  shared_examples "a refusal" do |reason|
    it "keeps the user in the convention and says why" do
      expect do
        delete user_convention_path(locale: :en)
      end.not_to change(UserConvention, :count)

      expect(response).to redirect_to(edit_user_registration_path(locale: :en))
      expect(flash[:alert]).to eq("You cannot leave this convention, because you have: #{reason}.")
    end
  end

  context "with a registrant" do
    before { FactoryBot.create(:competitor, user: user) }

    it_behaves_like "a refusal", "registrants (including deleted ones)"
  end

  context "with a deleted registrant" do
    before { FactoryBot.create(:competitor, user: user, deleted: true) }

    it_behaves_like "a refusal", "registrants (including deleted ones)"
  end

  context "with a payment" do
    before { FactoryBot.create(:payment, user: user) }

    it_behaves_like "a refusal", "payments"
  end

  context "with a refund" do
    before { FactoryBot.create(:refund, user: user) }

    it_behaves_like "a refusal", "refunds"
  end

  context "with access to another registrant" do
    before { FactoryBot.create(:additional_registrant_access, user: user) }

    it_behaves_like "a refusal", "access to other registrants (including invitations)"
  end

  context "as a judge" do
    before { FactoryBot.create(:judge, user: user) }

    it_behaves_like "a refusal", "a judge or volunteer role"
  end

  context "as a volunteer" do
    before { user.add_role(:data_entry_volunteer) }

    it_behaves_like "a refusal", "a judge or volunteer role"
  end
end
