# Where a convention sends a visitor who signed out there
module Auth
  class SignOutsController < BaseController
    # GET /sso/sign_out?request=<signed>
    def show
      sign_out_request = Sso::SignOutRequest.verify(params[:request])

      # Anyone can link here, so only sign out whoever the convention signed out.
      # Anybody else is asked first.
      if user_signed_in?
        return unless current_user.id == sign_out_request&.user_id

        sign_out(:user)
      end

      return redirect_to new_user_session_path unless sign_out_request

      forget_convention
      redirect_to "#{sign_out_request.tenant.base_url}/#{I18n.locale}/", allow_other_host: true
    end
  end
end
