# Helpers for the `js: true` feature specs
module JavascriptHelpers
  # Pick an option from a select2 box, given the id of the underlying <select>
  def select2(option, from:, search: nil)
    find("select##{from} + .select2-container .select2-selection").click
    find('.select2-container--open .select2-search__field').set(search) if search
    find('.select2-container--open .select2-results__option', text: option, exact_text: true).click
  end

  # Wait until jQuery's ready handlers, which set up the page, have run
  # Allows longer than Capybara's default wait: on a busy machine, the browser can
  # take more than those two seconds to answer
  def wait_for_page_scripts
    Timeout.timeout(15) do
      sleep 0.05 until page.evaluate_script('document.readyState === "complete" && !!window.jQuery && jQuery.isReady')
    end
  end

  # Stimulus loads each controller separately, after the page's other scripts
  def wait_for_controller(identifier)
    Timeout.timeout(15) do
      sleep 0.05 until page.evaluate_script("!!window.Stimulus && Stimulus.controllers.some(c => c.identifier === '#{identifier}')")
    end
  end
end

RSpec.configure do |config|
  config.include JavascriptHelpers, :js
end
