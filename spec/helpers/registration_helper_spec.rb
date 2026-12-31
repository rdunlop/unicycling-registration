require 'spec_helper'

describe RegistrationHelper do
  let(:user) { FactoryBot.create(:user) }

  def create_registrant_in_previous_convention(subdomain:, user_attributes:)
    FactoryBot.create(:tenant, subdomain: subdomain)
    FactoryBot.create(:user_convention, user: user, subdomain: subdomain)
    Apartment::Tenant.create(subdomain)
    reg = nil
    Apartment::Tenant.switch(subdomain) do
      reg = FactoryBot.create(:competitor, user: user, **user_attributes)
    end

    reg
  end

  shared_examples_for "return an empty array" do
    it "return an empty array" do
      expect(helper.previous_registrants_for(user)).to eq([])
    end
  end

  describe "previous_registrants_for" do
    it_behaves_like "return an empty array"

    context "with a registrant" do
      let!(:registrant) { FactoryBot.create(:competitor, user: user) }

      it_behaves_like "return an empty array"
    end

    context "with a registrant from a previous convention" do
      before do
        @old_registrant = create_registrant_in_previous_convention(
          subdomain: "other", user_attributes: { first_name: "Bob", last_name: "Smith" }
        )
      end

      it "returns the registrants with subdomain keys" do
        expect(helper.previous_registrants_for(user).map { |person| [person.subdomain, person.name, person.key] }).to eq(
          [
            ["other", "Bob Smith", RegistrantCopier.build_key("other", @old_registrant.id)]
          ]
        )
      end

      it "notes when the person is already registered here" do
        FactoryBot.create(:competitor, user: user, first_name: "bob", last_name: "Smith", birthday: @old_registrant.birthday)

        expect(helper.previous_registrants_for(user).map(&:registered_here?)).to eq([true])
      end

      context "with a 2nd, older convention" do
        before do
          travel(- 2.months) do
            @older_registrant = create_registrant_in_previous_convention(
              subdomain: "older", user_attributes: { first_name: "Robert", last_name: "Smith" }
            )
          end
        end

        it "returns the registrants in reverse calendar order" do
          expect(helper.previous_registrants_for(user).map(&:key)).to eq(
            [
              RegistrantCopier.build_key("other", @old_registrant.id),
              RegistrantCopier.build_key("older", @older_registrant.id)
            ]
          )
        end
      end

      context "with the same person at an older convention" do
        before do
          travel(- 2.months) do
            create_registrant_in_previous_convention(
              subdomain: "older", user_attributes: { first_name: "BOB", last_name: "Smith ", birthday: @old_registrant.birthday }
            )
          end
        end

        it "lists the person once, from the most recent registration" do
          people = helper.previous_registrants_for(user)

          expect(people.map(&:key)).to eq([RegistrantCopier.build_key("other", @old_registrant.id)])
          expect(people.first.other_subdomains).to eq(["older"])
        end
      end

      context "with somebody of the same name but another birthday" do
        before do
          create_registrant_in_previous_convention(
            subdomain: "older", user_attributes: { first_name: "Bob", last_name: "Smith", birthday: Date.new(1950, 1, 1) }
          )
        end

        it "lists them separately" do
          expect(helper.previous_registrants_for(user).size).to eq(2)
        end
      end
    end

    context "with an incomplete registrant in a previous convention" do
      before do
        @old_registrant = create_registrant_in_previous_convention(
          subdomain: "other", user_attributes: { first_name: "Bob", last_name: "Smith", status: "events" }
        )
      end

      it_behaves_like "return an empty array"
    end

    context "with a deleted registrant in a previous convention" do
      before do
        @old_registrant = create_registrant_in_previous_convention(
          subdomain: "other", user_attributes: { first_name: "Bob", last_name: "Smith", deleted: true }
        )
      end

      it_behaves_like "return an empty array"
    end
  end
end
