# frozen_string_literal: true

# After each test Capybara 3.40.0 clears the browser's storage for the origin
# "*", which Chrome rejects since version 158 ("* is not a valid URL"). This
# clears the cookies and the storage of the test server instead. Delete the file
# once a newer Capybara is out: https://github.com/teamcapybara/capybara/issues/2865
if Gem.loaded_specs.fetch('capybara').version == Gem::Version.new('3.40.0')
  Capybara::Selenium::Driver::ChromeDriver.prepend(Module.new do
    private

    def execute_cdp(command, params = {})
      return super unless command == 'Storage.clearDataForOrigin' && params[:origin] == '*'

      super('Network.clearBrowserCookies')
      super(command, { origin: Capybara.current_session.server.base_url, storageTypes: 'local_storage' })
    end
  end)
end
