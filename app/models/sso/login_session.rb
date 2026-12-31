# Which SsoLogin the signed-in user of this host belongs to. It is kept with the
# user in the session, under the digest of the login's token.
# Called from the Warden hooks in config/initializers/sso_logins.rb
module Sso
  module LoginSession
    KEY = "sso_login".freeze

    class << self
      include AuthHostHelper

      # A user was read from the session, or has just signed in
      def user_set(user, warden, scope:, event:)
        return if auth_host.blank?

        if event == :fetch
          sign_out_if_ended(warden, scope)
        elsif LoginHostConstraint.new.matches?(ActionDispatch::Request.new(warden.env))
          start(user, warden, scope: scope)
        else
          # Signed in on a convention itself, eg: with an access code.
          # The callback from the login host records its login afterwards.
          warden.session(scope).delete(KEY)
        end
      end

      def start(user, warden, scope: :user)
        SsoLogin.start!(user).tap { |login| record(login, warden, scope: scope) }
      end

      def record(login, warden, scope: :user)
        warden.session(scope)[KEY] = login.token_digest
      end

      def current(warden, scope: :user)
        digest = warden.session(scope)[KEY]
        SsoLogin.find_by(token_digest: digest) if digest
      end

      def signing_out(warden, scope:)
        return if auth_host.blank?

        # Not warden.session, which would read the user again while it is being signed out
        digest = warden.env["rack.session"]&.[]("warden.user.#{scope}.session")&.[](KEY)
        SsoLogin.end!(digest) if digest
      end

      private

      def sign_out_if_ended(warden, scope)
        digest = warden.session(scope)[KEY]
        # Sessions without a login are left alone
        return if digest.nil? || SsoLogin.live?(digest)

        # Devise's before_logout hook also removes this browser's remember-me cookie
        warden.logout(scope)
      end
    end
  end
end
