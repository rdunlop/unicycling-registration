# The conventions which the signed-in user has joined. Never any others.
module Auth
  class ConventionsController < BaseController
    before_action :authenticate_user!

    def index
      # Skips conventions which are gone
      @tenants = Tenant.where(subdomain: current_user.user_conventions.map(&:subdomain)).order(:id)
    end
  end
end
