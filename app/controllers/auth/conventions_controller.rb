# The conventions which the signed-in user has joined. Never any others.
module Auth
  class ConventionsController < BaseController
    include MyConventionsHelper

    before_action :authenticate_user!

    def index
      memberships = current_user.user_conventions.index_by(&:subdomain)

      @conventions = Tenant.joined_by(current_user).map do |tenant|
        {
          name: convention_name(tenant),
          url: convention_entry_url(tenant),
          leave_path: convention_membership_path(tenant),
          blockers: memberships.fetch(tenant.subdomain).leave_blockers
        }
      end
    end

    # DELETE /conventions/:id
    # Leave a convention. Its own account page can't be reached from here.
    def destroy
      tenant = Tenant.find(params[:id])
      user_convention = current_user.user_conventions.find_by!(subdomain: tenant.subdomain)

      blockers = user_convention.leave_blockers
      if blockers.any?
        reasons = blockers.map { |blocker| t("user_conventions.leave_blockers.#{blocker}") }
        flash[:alert] = t("user_conventions.destroy.refused", reasons: reasons.to_sentence)
      elsif user_convention.destroy
        # Signing in is what joins a convention, so nothing here may send them back to it
        forget_convention if context_tenant == tenant
        flash[:notice] = t("user_conventions.destroy.success")
      else
        flash[:alert] = t("user_conventions.destroy.failed")
      end

      redirect_to conventions_path, status: :see_other
    end
  end
end
