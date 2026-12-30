require "application_system_test_case"

class LayoutTest < ApplicationSystemTestCase
  # The browser is shared: the next test must not inherit the phone screen
  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  test "the user picks the dashboard columns" do
    sign_in
    click_button "Apri menu utente"
    click_link "Personalizza dashboard"
    select "Progetti attivi", from: "Seconda colonna"
    select "Da rispondere", from: "Terza colonna"
    click_button "Conferma"
    click_link "Va bene"

    assert_selector ".c-page-card__header", text: "Da rispondere"
    assert_equal [ "Task assegnati", "Progetti attivi", "Da rispondere" ], all(".c-page-card__header > span").map(&:text)
  end

  test "on phones a long title keeps the header as tall as a short one" do
    sign_in "tasks_index", "tasks_show", "tasks_edit"
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 1, mobile: false)

    visit tasks_show_path(tasks(:one))
    assert_no_selector "h1.is-long"
    short_height = header_height

    tasks(:one).update!(title: "Aggiornamento delle dipendenze e della sicurezza del portale clienti")
    visit tasks_show_path(tasks(:one))
    assert_selector "h1.is-long"
    assert_equal short_height, header_height
  end

  private

  def header_height
    evaluate_script("document.querySelector('.c-page-header').offsetHeight")
  end
end
