require "application_system_test_case"

class ThemeTest < ApplicationSystemTestCase
  setup do
    prefer_scheme "light"
    sign_in "projects_index"
  end

  teardown { prefer_scheme "" }

  test "light until the user picks another theme, kept across pages and reloads" do
    prefer_scheme "dark"
    page.refresh
    assert_theme "light"

    choose_theme "Scuro"
    assert_theme "dark"

    click_link "Progetti", match: :first
    assert_selector "h1", text: "Progetti"
    assert_theme "dark"

    visit root_path
    assert_theme "dark"
    choose_theme "Chiaro"
    assert_theme "light"
  end

  test "system theme follows the environment, live" do
    choose_theme "Sistema"
    assert_theme "light"

    prefer_scheme "dark"
    assert_theme "dark"

    page.refresh
    assert_theme "dark"

    prefer_scheme "light"
    assert_theme "light"
  end

  private

  def choose_theme(name)
    click_button "Apri menu utente"
    click_button name
    # The menu closes on the click
    assert_selector "button[aria-pressed=true]", text: name, visible: :all
  end

  def assert_theme(name)
    assert_selector "html[data-bs-theme=#{name}]"
  end

  def prefer_scheme(value)
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-color-scheme", value: value } ])
  end
end
