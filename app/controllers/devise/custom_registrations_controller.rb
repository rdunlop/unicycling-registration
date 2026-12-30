class Devise::CustomRegistrationsController < Devise::RegistrationsController
  include LegacyPasswordClearer
  include LoginHostPages
  include MovesToLoginHost

  # These come first, so that nothing is checked or created for a sign-up which is not allowed here
  before_action :start_sign_up_on_login_host, only: %i[new create], if: :convention_with_login_host?
  before_action :open_account_on_login_host, only: %i[edit update], if: :convention_with_login_host?
  before_action :require_convention_request, only: %i[new create], if: :login_host?
  before_action :check_for_existing_user, only: [:create]
  before_action :check_captcha, only: [:create]

  def check_captcha
    self.resource = build_resource(sign_up_params)

    return if verify_hcaptcha(model: resource)

    # This is the normal behavior of registration#create failure path
    clean_up_passwords resource
    set_minimum_password_length
    respond_with resource
  end

  def create
    if skip_user_creation_confirmation?
      devise_parameter_sanitizer.permit(:sign_up, keys: [:confirmed_at])
      params[:user][:confirmed_at] = Time.current
    end

    super
  end

  def update
    super do |resource|
      if resource.errors.empty?
        # clear_legacy_passwords(resource)
      end
    end
  end

  protected

  # If a user is trying to sign up, but they already have an account,
  # redirect them to the session-sign-in page
  def check_for_existing_user
    user = User.find_for_authentication(email: params[:user][:email])
    if user.present?
      flash[:alert] = t(".flash_error")
      redirect_to new_user_session_path(user: { email: params[:user][:email] })
    end
  end

  def after_inactive_sign_up_path_for(_resource)
    confirm_welcome_path
  end

  def after_update_path_for(resource)
    login_host? ? edit_user_registration_path : super
  end

  private

  def start_sign_up_on_login_host
    redirect_to sso_start_path(intent: "sign_up")
  end

  def open_account_on_login_host
    redirect_to sso_start_path(intent: "account", return_path: referring_path)
  end

  # The page of this convention which the visitor was on
  def referring_path
    referer = URI.parse(request.referer.to_s)
    referer.path if referer.host == request.host
  rescue URI::InvalidURIError
    nil
  end

  # Accounts are only made for someone whom a convention sent
  def require_convention_request
    return if stored_sso_request

    render "auth/registrations/start_from_convention", status: (request.post? ? :forbidden : :ok)
  end
end
