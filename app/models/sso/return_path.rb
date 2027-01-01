# The page a visitor returns to on their convention after signing in.
# It is only ever a path on that convention's own host.
module Sso
  module ReturnPath
    # Matches the locales of the routes
    LOCALE_PREFIX = %r{\A/(en|fr|de|hu|es|ja|ko|it|da|nl)(?=[/?]|\z)}

    # The path if it is relative, otherwise "/"
    def self.safe(path)
      relative?(path.to_s) ? path.to_s : "/"
    end

    def self.relative?(path)
      return false unless path.valid_encoding?
      # "//host" is another site, and browsers read "\" as "/" and drop tabs and newlines
      return false unless path.start_with?("/") && !path.start_with?("//")
      return false if path.match?(/[\\[:space:][:cntrl:]]/)

      uri = URI.parse(path)
      uri.scheme.nil? && uri.host.nil?
    rescue URI::Error
      false
    end

    # "/" or "/en", with or without a query
    def self.front_page?(path)
      path.split("?").first.to_s.sub(LOCALE_PREFIX, "").delete_suffix("/").empty?
    end

    # Adds the locale to a path without one, where the route takes a locale
    def self.localized(path, locale)
      path = safe(path)
      return path if path.match?(LOCALE_PREFIX)

      localized = "/#{locale}#{path.sub(%r{\A/(?=\?|\z)}, '')}"
      return path unless localized.match?(LOCALE_PREFIX)

      routed?(localized) ? localized : path
    end

    # eg: /admin and /tenants are outside of the locale scope
    def self.routed?(path)
      Rails.application.routes.recognize_path(path.split("?").first)
      true
    rescue ActionController::RoutingError
      false
    end
    private_class_method :relative?, :routed?
  end
end
