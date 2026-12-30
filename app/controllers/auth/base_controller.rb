# The base class for pages on the central login host.
# They belong to no convention, so they use the public schema and need no tenant.
module Auth
  class BaseController < ApplicationController
    include LoginHostPages

    before_action :skip_authorization
  end
end
