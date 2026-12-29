require 'spec_helper'

describe "Joining a convention by signing in" do
  let(:user) { FactoryBot.create(:user) }
  let(:subdomain) { Tenant.first.subdomain }
  let(:records) { UserConvention.where(user: user, subdomain: subdomain) }

  def sign_in_through_form
    post "/users/sign_in", params: { user: { email: user.email, password: "something" } }
  end

  context "when the user has not joined" do
    before { records.delete_all }

    it "adds one record and welcomes the user" do
      sign_in_through_form

      expect(records.count).to eq(1)
      expect(flash[:notice]).to eq("Welcome to #{subdomain}")
    end
  end

  context "when the user has already joined" do
    it "adds nothing and does not welcome the user again" do
      expect { sign_in_through_form }.not_to change(records, :count).from(1)

      expect(flash[:notice]).not_to eq("Welcome to #{subdomain}")
    end
  end

  context "when another sign-in adds the record first" do
    # The first lookup misses, as it would if the other request had not saved yet
    let(:lookups) { [] }

    before do
      user
      relation_class = UserConvention.all.class
      allow_any_instance_of(relation_class).to receive(:find_by).and_wrap_original do |find_by, *args|
        lookups << args
        find_by.call(*args) unless lookups.one?
      end
    end

    shared_examples "a second sign-in" do
      it "signs the user in without a welcome or a second record" do
        sign_in_through_form

        expect(lookups).not_to be_empty
        expect(response).to be_redirect
        expect(records.count).to eq(1)
        expect(flash[:notice]).not_to eq("Welcome to #{subdomain}")
      end
    end

    context "and the validation catches it" do
      it_behaves_like "a second sign-in"
    end

    context "and the index catches it" do
      # The other request saves after our validation has passed
      before do
        UserConvention.validators_on(:subdomain).grep(ActiveRecord::Validations::UniquenessValidator).each do |validator|
          allow(validator).to receive(:validate_each)
        end
      end

      it_behaves_like "a second sign-in"
    end
  end
end
