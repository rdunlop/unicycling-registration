require 'spec_helper'

describe UserConvention do
  let(:user) { FactoryBot.create(:user) }
  # the user factory has already joined the user to this convention
  let(:subdomain) { Tenant.first.subdomain }

  it "does not allow a second record for the same user and convention" do
    user_convention = FactoryBot.build(:user_convention, user: user, subdomain: subdomain)

    expect(user_convention).not_to be_valid
    expect(user_convention.errors[:subdomain]).to be_present
  end

  it "allows the same user in another convention" do
    expect(FactoryBot.build(:user_convention, user: user, subdomain: "other")).to be_valid
  end

  it "allows another user in the same convention" do
    FactoryBot.create(:user_convention, user: user, subdomain: "other")

    expect(FactoryBot.build(:user_convention, subdomain: "other")).to be_valid
  end

  it "is unique in the database, without the validation" do
    user_convention = FactoryBot.build(:user_convention, user: user, subdomain: subdomain)

    expect { user_convention.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end
end
