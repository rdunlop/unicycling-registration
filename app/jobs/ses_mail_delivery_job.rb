# Delivers an email, and tries again later if Amazon SES throttles it.
#
# SES rejects a throttled request as a whole, so sending it again does not
# give anybody a second copy.
class SesMailDeliveryJob < ActionMailer::MailDeliveryJob
  # The jitter keeps jobs which were throttled together from retrying together
  retry_on "Aws::SES::Errors::Throttling", wait: :polynomially_longer, attempts: 10, jitter: 0.5
end
