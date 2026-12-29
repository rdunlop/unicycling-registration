# == Schema Information
#
# Table name: public.tenants
#
#  id                 :integer          not null, primary key
#  subdomain          :string
#  description        :string
#  created_at         :datetime
#  updated_at         :datetime
#  admin_upgrade_code :string
#
# Indexes
#
#  index_tenants_on_subdomain  (subdomain)
#

require 'spec_helper'

describe Tenant do
  let!(:tenant) { FactoryBot.create(:tenant, subdomain: "robin") }

  context "without a hostname" do
    it "returns nil for a nil host" do
      expect(described_class.find_tenant_by_hostname(nil)).to be_nil
    end

    it "returns nil for a blank host" do
      expect(described_class.find_tenant_by_hostname("")).to be_nil
    end
  end

  context "with tenant aliases" do
    let!(:alias1) { FactoryBot.create(:tenant_alias, website_alias: "reg.robinsite.com", tenant: tenant) }
    let!(:alias2) { FactoryBot.create(:tenant_alias, website_alias: "reg.nationals.com", tenant: tenant) }

    it "matches the alias" do
      expect(described_class.find_tenant_by_hostname("reg.robinsite.com")).to eq(tenant)
    end

    it "returns nil for no match" do
      expect(described_class.find_tenant_by_hostname("reg.elsewhere.com")).to be_nil
    end

    context "with a primary_domain alias" do
      let!(:alias3) { FactoryBot.create(:tenant_alias, website_alias: "my.website.com", tenant: tenant, primary_domain: true) }

      it "uses the default_host_domain and subdomain for default mailer" do
        expect(tenant.base_url).to eq("http://my.website.com")
      end
    end

    it "uses the default_host_domain and subdomain for default mailer" do
      expect(tenant.base_url).to eq("http://robin.localhost.dev")
    end
  end

  context "ensure valid subdomain" do
    it "trims trailing spaces" do
      tenant = FactoryBot.build(:tenant, subdomain: "testing ")
      tenant.save
      expect(tenant.subdomain).to eq("testing")
    end

    it "trims leading spaces" do
      tenant = FactoryBot.build(:tenant, subdomain: " testing")
      tenant.save
      expect(tenant.subdomain).to eq("testing")
    end

    it "doesn't allow subdomain with spaces" do
      tenant = FactoryBot.build(:tenant, subdomain: "not allowed")
      expect(tenant).not_to be_valid
    end

    it "lowercases the subdomain if it has uppercase characters" do
      tenant = FactoryBot.build(:tenant, subdomain: "A-THING")
      expect(tenant).to be_valid
      expect(tenant.subdomain).to eq("a-thing")
    end
  end

  describe "reserved subdomains" do
    before do
      allow(Rails.configuration).to receive_messages(auth_subdomain: "login", translations_subdomain: "Translate")
    end

    ["login", "www", "translate", " LOGIN ", "WWW"].each do |subdomain|
      it "refuses #{subdomain.inspect} for a new tenant" do
        new_tenant = FactoryBot.build(:tenant, subdomain: subdomain)

        expect(new_tenant).not_to be_valid
        expect(new_tenant.errors[:subdomain]).to eq(["is reserved"])
      end

      it "refuses to rename a tenant to #{subdomain.inspect}" do
        expect(tenant.update(subdomain: subdomain)).to be(false)
      end
    end

    ["login", "www", "translate"].each do |subdomain|
      it "still saves a tenant which is already called #{subdomain.inspect}" do
        tenant.update_column(:subdomain, subdomain)

        expect(tenant.update(description: "Renamed")).to be(true)
      end
    end

    it "only reserves www when nothing is configured" do
      allow(Rails.configuration).to receive_messages(auth_subdomain: nil, translations_subdomain: "")

      expect(FactoryBot.build(:tenant, subdomain: "login")).to be_valid
      expect(FactoryBot.build(:tenant, subdomain: "www")).not_to be_valid
    end
  end

  context "without tenant aliases" do
    it "matches based on the subdomain" do
      expect(described_class.find_tenant_by_hostname("robin.localhost.dev")).to eq(tenant)
    end
  end
end
