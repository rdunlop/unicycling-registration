# Where a convention sends a visitor to be signed in
module Auth
  class SsoRequestsController < BaseController
    # GET /sso/authorize?request=<signed>
    def show
      sso_request = Sso::Request.verify(params[:request])
      return refuse_request unless sso_request

      remember_convention(sso_request.tenant, sso_request.return_path)

      if !user_signed_in?
        # Kept so that signing in can continue to the convention
        session[:sso_request] = params[:request]
        redirect_to sso_request.sign_up? ? new_user_registration_path : new_user_session_path
      elsif sso_request.account?
        session.delete(:sso_request)
        redirect_to edit_user_registration_path
      else
        redirect_to_convention(sso_request)
      end
    end

    # GET /sso/continue
    # For someone who signed in after the convention's request had expired, or who
    # followed an email link: the convention makes a new request.
    def continue
      return redirect_to new_user_session_path unless user_signed_in?

      tenant = context_tenant
      return redirect_to conventions_path unless tenant

      start = sso_start_path(return_path: session.dig(:sso_convention, "return_path"))
      forget_convention
      redirect_to "#{tenant.base_url}#{start}", allow_other_host: true
    end

    private

    # The host comes only from the tenant, never from anything in the URL
    def redirect_to_convention(sso_request)
      forget_convention
      # Someone signed in before logins were recorded gets one now
      login = Sso::LoginSession.current(warden) || Sso::LoginSession.start(current_user, warden)
      code = SsoCode.issue!(user: current_user, sso_request: sso_request, locale: I18n.locale, sso_login: login)
      callback = sso_callback_path(locale: I18n.locale, code: code, state: sso_request.state)

      redirect_to "#{sso_request.tenant.base_url}#{callback}", allow_other_host: true
    end

    def refuse_request
      Rails.logger.warn("[SSO] sign-in request refused: invalid, expired, or for no convention")
      forget_convention
      redirect_to new_user_session_path
    end
  end
end
