class UserConventionsController < ApplicationController
  before_action :authenticate_user!

  # DELETE /user_convention
  # Leave the current convention
  def destroy
    user_convention = current_user.user_conventions.find_by!(subdomain: Apartment::Tenant.current)
    authorize user_convention

    blockers = user_convention.leave_blockers
    if blockers.any?
      reasons = blockers.map { |blocker| t("user_conventions.leave_blockers.#{blocker}") }
      flash[:alert] = t("user_conventions.destroy.refused", reasons: reasons.to_sentence)
      redirect_to edit_user_registration_path
    elsif user_convention.destroy
      # Signing in is what joins a convention, so don't leave them signed in to one they have left
      sign_out current_user
      flash[:notice] = t("user_conventions.destroy.success")
      redirect_to new_user_session_path
    else
      flash[:alert] = t("user_conventions.destroy.failed")
      redirect_to edit_user_registration_path
    end
  end
end
