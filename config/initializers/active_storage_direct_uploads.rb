# Bots post to the direct upload route without a CSRF token. Those requests are
# still rejected with a 422, but handling the error here keeps them out of
# Rollbar. On other controllers InvalidAuthenticityToken can mean a real
# problem, so it is not ignored in the Rollbar config.
Rails.application.config.to_prepare do
  ActiveStorage::DirectUploadsController.rescue_from(ActionController::InvalidAuthenticityToken) do
    head :unprocessable_content
  end
end
