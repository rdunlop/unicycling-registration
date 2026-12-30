# A convention asking the login host to sign somebody in.
# Every host is the same application, so a signature shows that a convention made it.
module Sso
  class Request
    LIFETIME = 15.minutes
    # "account" asks for the account settings instead of a sign-in code
    INTENTS = %w[sign_in sign_up account].freeze
    # The login host keeps the request in its session, a cookie which holds 4 KB
    MAX_TOKEN_BYTESIZE = 2048

    attr_reader :tenant, :return_path, :state, :locale, :intent, :kiosk

    def self.sign(tenant:, return_path:, state:, locale:, intent:, kiosk:)
      payload = {
        "tenant_id" => tenant.id,
        "return_path" => ReturnPath.safe(return_path),
        "state" => state,
        "locale" => locale.to_s,
        "intent" => INTENTS.include?(intent) ? intent : INTENTS.first,
        "kiosk" => kiosk
      }
      token = verifier.generate(payload, expires_in: LIFETIME)
      return token if token.bytesize <= MAX_TOKEN_BYTESIZE

      verifier.generate(payload.merge("return_path" => "/"), expires_in: LIFETIME)
    end

    # nil when the signature is wrong or too old, or the convention is gone
    def self.verify(token)
      payload = verifier.verified(token.to_s)
      return unless payload

      tenant = Tenant.find_by(id: payload["tenant_id"])
      new(tenant, payload) if tenant
    end

    def self.verifier
      Rails.application.message_verifier(:sso_request)
    end

    def initialize(tenant, payload)
      @tenant = tenant
      @return_path = ReturnPath.safe(payload["return_path"])
      @state = payload["state"]
      @locale = payload["locale"]
      @intent = payload["intent"]
      @kiosk = payload["kiosk"] == true
    end

    def sign_up?
      intent == "sign_up"
    end

    def account?
      intent == "account"
    end
  end
end
