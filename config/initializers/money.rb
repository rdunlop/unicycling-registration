# The money gem no longer has a default currency, and it changed its default
# rounding mode, so both are set here.
Money.default_currency = Money::Currency.new("USD")
# Round half a cent to the even cent ("banker's rounding")
Money.rounding_mode = BigDecimal::ROUND_HALF_EVEN
Money.locale_backend = :currency
