# A convention's side of signing in on the central login host
module Sso
  class SessionsController < ApplicationController
    before_action :skip_authorization

    # GET /sso/start?return_path=/registrants&intent=sign_up
    def new
      # The state is kept in this host's session, so start on the host the callback goes to
      return redirect_to_canonical_host unless canonical_host?

      session[:sso_state] = SecureRandom.urlsafe_base64(32)
      token = Sso::Request.sign(
        tenant: @tenant,
        return_path: params[:return_path],
        state: session[:sso_state],
        locale: I18n.locale,
        intent: params[:intent],
        kiosk: allow_reg_modifications?
      )

      redirect_to "#{auth_base_url}#{sso_authorize_path(request: token)}", allow_other_host: true
    end

    # GET /sso/callback?code=…&state=…
    def callback
      result = SsoCode.redeem(code: params[:code], tenant: @tenant, state: params[:state], session_state: session[:sso_state])
      return refuse(result) if result.is_a?(Symbol)

      session.delete(:sso_state)
      # Warden renews the session id here, which protects against session fixation
      sign_in(:user, result.user)
      join_convention(result.user)

      redirect_to Sso::ReturnPath.localized(result.return_path, result.locale)
    end

    private

    def canonical_host?
      URI.parse(@tenant.base_url).host.casecmp?(request.host)
    end

    def redirect_to_canonical_host
      start = sso_start_path(return_path: params[:return_path]&.to_s, intent: params[:intent]&.to_s)
      redirect_to "#{@tenant.base_url}#{start}", allow_other_host: true
    end

    def join_convention(user)
      subdomain = @tenant.subdomain
      return if user.user_conventions.exists?(subdomain: subdomain)

      begin
        user.user_conventions.find_or_create_by!(subdomain: subdomain)
      rescue ActiveRecord::RecordInvalid
        # A simultaneous sign-in got there first
        raise unless user.user_conventions.exists?(subdomain: subdomain)

        return
      end
      flash[:notice] = I18n.t("application.subdomain.welcome", subdomain: subdomain)
    end

    def refuse(reason)
      Rails.logger.warn("[SSO] sign-in code refused: #{reason}, convention: #{@tenant.subdomain}")
      render :failure, status: :forbidden
    end
  end
end
