# Where a convention sends a visitor to be signed in
module Auth
  class SsoRequestsController < BaseController
    # GET /sso/authorize?request=<signed>
    def show
      sso_request = Sso::Request.verify(params[:request])
      return refuse_request unless sso_request

      if user_signed_in?
        redirect_to_convention(sso_request)
      else
        # Kept so that signing in can continue to the convention
        session[:sso_request] = params[:request]
        redirect_to sso_request.sign_up? ? new_user_registration_path : new_user_session_path
      end
    end

    private

    # The host comes only from the tenant, never from anything in the URL
    def redirect_to_convention(sso_request)
      session.delete(:sso_request)
      code = SsoCode.issue!(user: current_user, sso_request: sso_request, locale: I18n.locale)
      callback = sso_callback_path(locale: I18n.locale, code: code, state: sso_request.state)

      redirect_to "#{sso_request.tenant.base_url}#{callback}", allow_other_host: true
    end

    def refuse_request
      Rails.logger.warn("[SSO] sign-in request refused: invalid, expired, or for no convention")
      session.delete(:sso_request)
      redirect_to new_user_session_path
    end
  end
end
