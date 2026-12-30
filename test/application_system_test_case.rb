require "test_helper"

# Icon-only controls are found by their aria-label.
Capybara.enable_aria_label = true

# Capybara 3.40 resets the browser by clearing the storage of origin "*", which recent Chrome versions
# refuse ("* is not a valid URL"): clear the one of the test server. To drop once Capybara fixes it.
module ChromeStorageReset
  private

  def execute_cdp(cmd, params = {})
    params = params.merge(origin: session.server_url) if params[:origin] == "*"
    super
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeStorageReset)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # Only the test server is reachable: a page that needs a CDN fails here
  LOCAL_ONLY = "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1, EXCLUDE localhost".freeze

  driven_by :selenium, using: ENV["HEADED"] ? :chrome : :headless_chrome, screen_size: [ 1400, 1000 ] do |options|
    options.add_argument(LOCAL_ONLY)
    # The test password is a leaked one: Chrome's warning after the login would swallow clicks and keys
    options.add_preference("profile.password_manager_leak_detection", false)
  end

  setup { @user = users(:one) }

  # Both login steps, as the user does them: password, then authenticator code
  def sign_in(*policies)
    policies.each { |policy| @user.users_policies.create!(policy: policy) }
    @user.update!(otp_secret: ROTP::Base32.random, otp_last_step: nil)

    visit authentication_login_path
    # Turbo and Stimulus stay loaded from here on: no click lands before they are ready
    page.evaluate_async_script("import('application').then(arguments[0])")
    fill_in "Email", with: @user.email
    fill_in "Password", with: "password123"
    click_button "Conferma"
    fill_in "code", with: ROTP::TOTP.new(@user.otp_secret).now
    click_button "Verifica"
    assert_selector "h1", text: Date.today.strftime("%d/%m")
  end

  def press(*keys)
    page.send_keys(*keys)
  end
end
