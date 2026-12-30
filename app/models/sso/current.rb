module Sso
  # The convention which a visitor of the login host came from, during one request
  class Current < ActiveSupport::CurrentAttributes
    attribute :tenant
  end
end
