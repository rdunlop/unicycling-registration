# For the layout of the pages of the central login host
module LoginHostPagesHelper
  # The page being shown, in another language
  def login_host_locale_path(locale)
    # A form which failed was posted to an address which can't be followed
    path = request.get? || request.head? ? request.fullpath : login_host_form_path
    "/#{locale}#{path.sub(Sso::ReturnPath::LOCALE_PREFIX, '')}"
  end

  private

  def login_host_form_path
    case controller_name
    when "custom_registrations" then user_signed_in? ? edit_user_registration_path : new_user_registration_path
    when "custom_passwords" then new_user_password_path
    when "custom_confirmations" then new_user_confirmation_path
    else new_user_session_path
    end
  end
end
