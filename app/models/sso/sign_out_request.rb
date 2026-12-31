# A convention asking the login host to sign out the same person there
module Sso
  class SignOutRequest
    LIFETIME = 1.minute

    attr_reader :tenant, :user_id

    def self.sign(tenant:, user:)
      verifier.generate({ "tenant_id" => tenant.id, "user_id" => user.id }, expires_in: LIFETIME)
    end

    # nil when the signature is wrong or too old, or the convention is gone
    def self.verify(token)
      payload = verifier.verified(token.to_s)
      return unless payload

      tenant = Tenant.find_by(id: payload["tenant_id"])
      new(tenant, payload["user_id"]) if tenant
    end

    def self.verifier
      Rails.application.message_verifier(:sso_sign_out)
    end

    def initialize(tenant, user_id)
      @tenant = tenant
      @user_id = user_id
    end
  end
end
