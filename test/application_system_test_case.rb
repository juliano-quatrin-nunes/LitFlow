require "test_helper"

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome do |options|
    options.add_argument("--window-size=1400,1400")
  end

  def after_teardown
    # Chrome 158 rejects Capybara's wildcard storage reset. A fresh browser also clears its cookies.
    Capybara.current_session.driver.quit
    super
  end
end
