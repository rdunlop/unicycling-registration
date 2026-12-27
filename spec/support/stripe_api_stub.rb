# Answer Stripe API calls without touching the network.
#
# The stub sits below the gem's request building and response parsing, so specs
# exercise the real gem: parameter encoding, the Stripe-Version header, resource
# deserialization and error classes.
module StripeApiStub
  Request = Struct.new(:http_method, :path, :params, :headers, keyword_init: true)

  def stripe_requests
    @stripe_requests ||= []
  end

  # responses are consumed in order; each is [status, body_hash]
  def stub_stripe_api(*responses)
    requests = stripe_requests
    allow_any_instance_of(Stripe::ConnectionManager).to receive(:execute_request) do |_manager, method, uri, **options|
      requests << Request.new(
        http_method: method,
        path: URI.parse(uri).path,
        params: Rack::Utils.parse_nested_query(options[:body]),
        headers: options[:headers]
      )
      status, body = responses.shift || raise("Unexpected Stripe request: #{method} #{uri}")
      response = Net::HTTPResponse::CODE_TO_OBJ.fetch(status.to_s).new("1.1", status.to_s, "")
      response.instance_variable_set(:@body, body.to_json)
      response.instance_variable_set(:@read, true)
      response
    end
  end
end

RSpec.configure do |config|
  config.include StripeApiStub, :stripe

  # the application sets these globally, so put them back afterwards
  config.around(:each, :stripe) do |example|
    api_key = Stripe.api_key
    api_version = Stripe.api_version
    example.run
    Stripe.api_key = api_key
    Stripe.api_version = api_version
  end
end
