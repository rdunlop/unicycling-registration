# Names a convention in a link to the login host, such as one in an email, which
# may be opened on a device which never visited that convention.
module Sso
  module ConventionParam
    def self.sign(tenant_id)
      verifier.generate(tenant_id)
    end

    # nil when the signature is wrong, or the convention is gone
    def self.find(param)
      tenant_id = verifier.verified(param.to_s)
      Tenant.find_by(id: tenant_id) if tenant_id
    end

    def self.verifier
      Rails.application.message_verifier(:sso_convention)
    end
  end
end
