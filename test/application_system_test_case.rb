# frozen_string_literal: true

require 'test_helper'
require_relative 'support/capybara_chrome_reset'

# A failed test leaves a screenshot and the HTML of the page in tmp/screenshots
# and prints both paths.
ENV['RAILS_SYSTEM_TESTING_SCREENSHOT_HTML'] ||= '1'

# Selenium reports each run to plausible.io otherwise, and waits for it.
ENV['SE_AVOID_STATS'] ||= 'true'

Capybara.configure do |config|
  # No transitions to wait for, and no half-open menus on screenshots.
  config.disable_animation = true
  # Find icon buttons by what a screen reader calls them: click_on 'Menü'.
  config.enable_aria_label = true
end

# Runs the app in headless Chrome. HEADED=1 shows the browser. Selenium fetches
# the matching chromedriver by itself.
#
# The browser reaches the test server only, so that no test depends on map tiles
# or sends requests to somebody else's server. An error in the browser console
# fails the test it happened in.
class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: (ENV['HEADED'] ? :chrome : :headless_chrome), screen_size: [1400, 1400] do |options|
    options.add_argument('--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1, EXCLUDE localhost')
    options.add_option('goog:loggingPrefs', { browser: 'ALL' })
  end

  teardown do
    errors = console_errors
    # Rails has taken its screenshot already, if the test failed by itself.
    take_screenshot if errors.any? && !failed?
    use_desktop
    assert_empty errors, 'Errors in the browser console'
  end

  # Gives the page the size of a phone. Chrome does not make its window that
  # narrow, so this emulates the screen instead.
  def use_phone(width: 390, height: 844)
    page.driver.browser.execute_cdp('Emulation.setDeviceMetricsOverride', width:, height:, deviceScaleFactor: 1, mobile: true)
  end

  def use_desktop
    page.driver.browser.execute_cdp('Emulation.clearDeviceMetricsOverride')
  end

  # Nothing sticks out to the side: the usual way for a page to break on a phone.
  def assert_no_sideways_scroll
    overflow = evaluate_script('document.documentElement.scrollWidth - document.documentElement.clientWidth')

    assert_equal 0, overflow, "#{current_path} is #{overflow}px wider than the screen"
  end

  # For a menu or popup: one that runs off to the left causes no scrolling.
  def assert_fits_screen(selector)
    left, right = find(selector).evaluate_script('[this.getBoundingClientRect().left, this.getBoundingClientRect().right]')

    assert_operator left, :>=, 0, "#{selector} runs off the left edge"
    assert_operator right, :<=, evaluate_script('document.documentElement.clientWidth'), "#{selector} runs off the right edge"
  end

  private

  # Reading the log empties it. Requests to other hosts fail by design.
  def console_errors
    page.driver.browser.logs.get(:browser).select { |entry| entry.level == 'SEVERE' }.map(&:message)
        .grep_v(/ERR_NAME_NOT_RESOLVED/)
  end
end
