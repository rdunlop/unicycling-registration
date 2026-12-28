require "spec_helper"
require "request_helper"

RSpec.describe "Avo resources", type: :request do
  records = {
    "Competition" => -> { FactoryBot.create(:competition) },
    "ContactDetail" => -> { FactoryBot.create(:contact_detail) },
    "Event" => -> { FactoryBot.create(:event) },
    "EventChoice" => -> { FactoryBot.create(:event_choice) },
    "EventConfiguration" => -> { FactoryBot.create(:event_configuration) },
    "ExpenseItem" => -> { FactoryBot.create(:expense_item) },
    "LodgingPackage" => -> { FactoryBot.create(:lodging_package) },
    "LodgingPackageDay" => -> { FactoryBot.create(:lodging_package_day) },
    "Payment" => -> { FactoryBot.create(:payment) },
    "PaymentDetail" => -> { FactoryBot.create(:payment_detail) },
    "Registrant" => -> { FactoryBot.create(:competitor) },
    "RegistrantBestTime" => -> { FactoryBot.create(:registrant_best_time) },
    "RegistrantChoice" => -> { FactoryBot.create(:registrant_choice) },
    "RegistrantEventSignUp" => -> { FactoryBot.create(:registrant_event_sign_up) },
    "RegistrantExpenseItem" => -> { FactoryBot.create(:registrant_expense_item) },
    "TrialsResult" => -> { FactoryBot.create(:trials_result) },
    "User" => -> { FactoryBot.create(:user) },
    "Version" => -> { PaperTrail::Version.create!(item_type: "User", item_id: 1, event: "update") }
  }

  before { login(FactoryBot.create(:super_admin_user)) }

  it "covers every resource" do
    files = Rails.root.glob("app/avo/resources/*.rb").map { |file| file.basename(".rb").to_s.camelize }

    expect(records.keys).to match_array(files)
  end

  records.each do |name, create_record|
    describe name do
      let(:resource) { "Avo::Resources::#{name}".constantize }
      let(:index_path) { "/admin/resources/#{resource.route_key}" }
      let!(:record) { instance_exec(&create_record) }

      it "loads the index page" do
        get index_path

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("#{index_path}/#{record.to_param}")
      end

      it "loads the show page" do
        get "#{index_path}/#{record.to_param}"

        expect(response).to have_http_status(:ok)
      end
    end
  end

  # The versions table on a show page is a separate, lazily loaded request.
  %w[Payment Registrant User].each do |name|
    it "loads the versions of a #{name}" do
      record = instance_exec(&records.fetch(name))
      version = PaperTrail::Version.create!(item_type: name, item_id: record.id, event: "update")
      route_key = "Avo::Resources::#{name}".constantize.route_key

      get "/admin/resources/#{route_key}/#{record.to_param}/versions",
          params: { turbo_frame: "has_many_field_show_versions" }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("/admin/resources/#{Avo::Resources::Version.route_key}/#{version.id}")
    end
  end
end
