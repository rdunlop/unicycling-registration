class Devise::CustomSessionsController < Devise::SessionsController
  include LoginHostPages
  include MovesToLoginHost

  # On a convention this page stays only for its access-code and volunteer links
  def new
    return super unless convention_with_login_host?

    # A volunteer's wrong password brings Devise back here
    return render "permissions/volunteer" if request.post? && volunteers?

    # Set when the visitor asked for a page which needs them to be signed in
    return_path = stored_location_for(:user)
    return redirect_to sso_start_path(return_path: return_path) if return_path.present?

    if request.post? || allow_reg_modifications? || volunteers?
      self.resource = resource_class.new
      render "devise/sessions/new_on_convention"
    else
      redirect_to sso_start_path
    end
  end

  # Signing out on a convention also signs out on the login host, which has
  # its own session and remember-me cookie
  def destroy
    if convention_with_login_host? && current_user && @tenant && verified_request?
      @sign_out_request = Sso::SignOutRequest.sign(tenant: @tenant, user: current_user)
    end

    super
  end

  protected

  def respond_to_on_destroy(**options)
    return super unless @sign_out_request

    redirect_to "#{auth_base_url}#{sso_sign_out_path(request: @sign_out_request)}",
                status: Devise.responder.redirect_status, allow_other_host: true
  end

  # Keep using Devise's own messages
  def translation_scope
    "devise.sessions"
  end

  private

  def volunteers?
    User.with_role(:data_entry_volunteer).any?
  end
end
