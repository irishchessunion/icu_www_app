# Chrome 158 rejects the "*" origin that Capybara 3.40's ChromeDriver#reset! passes to Storage.clearDataForOrigin,
# which fails every JS example (teamcapybara/capybara#2865). When it does, clear all cookies and the test server's
# storage instead, as the proposed fix does (teamcapybara/capybara#2868).
# shortcut: patches Capybara's private reset path; delete this file once a Capybara release fixes #2865.
require "capybara/selenium/driver"
require "capybara/selenium/driver_specializations/chrome_driver"

Capybara::Selenium::Driver::ChromeDriver.prepend(Module.new do
  def execute_cdp(cmd, **args)
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError
    raise unless cmd == "Storage.clearDataForOrigin" && args[:origin] == "*"

    super("Network.clearBrowserCookies")
    server = Capybara.current_session.server
    super(cmd, **args, origin: server.base_url) if server
  end
end)
