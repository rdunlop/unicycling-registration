# Behaviour of the pages served by the central login host. Devise's controllers
# serve the conventions too, so all of it depends on which host was asked.
module LoginHostPages
  extend ActiveSupport::Concern
  include ConventionNamesHelper

  included do
    # Ahead of everything else, because authentication can already run in the
    # first before_action, and it needs both of these
    prepend_before_action :use_convention_context, if: :login_host?
    prepend_around_action :use_public_schema, if: :login_host?
    skip_before_action :load_tenant, if: :login_host?
    layout :login_host_layout

    helper_method :login_host?, :context_tenant, :convention_url, :convention_front_url,
                  :convention_roles, :current_config_available_locales
  end

  private

  def login_host?
    LoginHostConstraint.new.matches?(request)
  end

  def convention_with_login_host?
    ConventionHostConstraint.new.matches?(request)
  end

  def login_host_layout
    login_host? ? "auth" : "application"
  end

  def use_public_schema(&block)
    Apartment::Tenant.switch("public", &block)
  end

  # Any convention may send its users here, so offer every language,
  # not only those which the public schema's configuration enables.
  def current_config_available_locales
    login_host? ? EventConfiguration.all_available_languages : super
  end

  # Without a tenant, an unset TRANSLATIONS_SUBDOMAIN would otherwise match
  def translation_domain?
    login_host? ? false : super
  end

  def use_convention_context
    # The sign-in and sign-up pages here have their own templates, so that
    # a convention's own pages stay as they are
    request.variant = :login_host
    named = Sso::ConventionParam.find(params[:convention]) if params[:convention].present?
    remember_convention(named) if named
    Sso::Current.tenant = context_tenant
  end

  # The convention to return to. Unlike the signed request, this does not expire,
  # so that someone who takes a long time still gets back.
  def remember_convention(tenant, return_path = nil)
    stored = session[:sso_convention]
    if stored && stored["tenant_id"] == tenant.id
      return_path ||= stored["return_path"]
    end
    session.delete(:sso_request) unless stored_sso_request&.tenant == tenant
    session[:sso_convention] = { "tenant_id" => tenant.id, "return_path" => return_path || "/" }
  end

  def forget_convention
    session.delete(:sso_request)
    session.delete(:sso_convention)
  end

  # nil once it has expired
  def stored_sso_request
    Sso::Request.verify(session[:sso_request]) if session[:sso_request]
  end

  def context_tenant
    stored_sso_request&.tenant || Tenant.find_by(id: session.dig(:sso_convention, "tenant_id"))
  end

  # Where someone who is signed in on the login host goes next
  def login_host_destination
    # Devise can ask for this before the locale of the request has been set
    set_locale

    return sso_authorize_path(request: session[:sso_request]) if stored_sso_request
    return sso_continue_path if context_tenant

    stored_location_for(:user) || conventions_path
  end

  # The login host must never add a UserConvention for "public",
  # so this does not go on to ApplicationHelper's version there.
  def after_sign_in_path_for(resource)
    login_host? ? login_host_destination : super
  end

  def after_sign_out_path_for(resource_or_scope)
    login_host? ? new_user_session_path : super
  end

  # On a kiosk, the convention says so in its signed request: the cookie is its own
  def skip_user_creation_confirmation?
    return super unless login_host?

    Rails.configuration.mail_skip_confirmation || stored_sso_request&.kiosk == true
  end

  # A page of the convention which the visitor came from
  def convention_url(tenant)
    return_path = session.dig(:sso_convention, "return_path")
    "#{tenant.base_url}#{Sso::ReturnPath.localized(return_path || '/', I18n.locale)}"
  end

  # For someone who is not signed in. The page they came from could need them to
  # sign in, and would send them straight back here.
  def convention_front_url(tenant)
    "#{tenant.base_url}#{Sso::ReturnPath.localized('/', I18n.locale)}"
  end

  # Roles are stored separately by each convention
  def convention_roles(user, tenant)
    Apartment::Tenant.switch(tenant.subdomain) { user.roles.reload.to_a }
  end
end
