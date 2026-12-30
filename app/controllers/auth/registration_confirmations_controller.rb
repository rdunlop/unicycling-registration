# "Check your email", after signing up
module Auth
  class RegistrationConfirmationsController < BaseController
    def show
      render "welcome/confirm"
    end
  end
end
