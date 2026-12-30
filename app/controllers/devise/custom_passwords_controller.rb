class Devise::CustomPasswordsController < Devise::PasswordsController
  include LegacyPasswordClearer
  include LoginHostPages
  include MovesToLoginHost

  before_action :move_to_login_host, if: :convention_with_login_host?

  def update
    super do |resource|
      if resource.errors.empty?
        # clear_legacy_passwords(resource)
      end
    end
  end

  private

  def move_to_login_host
    token = params[:reset_password_token].presence || params.dig(:user, :reset_password_token).presence
    path = if token.is_a?(String)
             edit_user_password_path(reset_password_token: token, convention: convention_param)
           else
             new_user_password_path(convention: convention_param)
           end
    redirect_to_login_host(path)
  end
end
