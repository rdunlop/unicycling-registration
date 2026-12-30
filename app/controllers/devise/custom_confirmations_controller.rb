class Devise::CustomConfirmationsController < Devise::ConfirmationsController
  include LoginHostPages
  include MovesToLoginHost

  before_action :move_to_login_host, if: :convention_with_login_host?

  protected

  # Keep using Devise's own messages
  def translation_scope
    "devise.confirmations"
  end

  def after_confirmation_path_for(resource_name, resource)
    return super unless login_host?

    signed_in?(resource_name) ? login_host_destination : new_session_path(resource_name)
  end

  private

  def move_to_login_host
    token = params[:confirmation_token]
    path = if token.is_a?(String) && token.present?
             user_confirmation_path(confirmation_token: token, convention: convention_param)
           else
             new_user_confirmation_path(convention: convention_param)
           end
    redirect_to_login_host(path)
  end
end
