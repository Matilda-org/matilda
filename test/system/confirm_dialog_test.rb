require "application_system_test_case"

class ConfirmDialogTest < ApplicationSystemTestCase
  test "a destructive action runs only after its confirmation" do
    tasks(:one).add_manual_track!(user: @user, date: Date.current, duration: 1800)
    sign_in "tasks_index", "tasks_track"
    visit tasks_tracks_path

    click_link "Elimina tracking"
    within("dialog") { click_button "Annulla" }
    assert_no_selector "dialog"

    click_link "Elimina tracking"
    assert_selector "dialog", text: "Vuoi eliminare questo tracking?"
    press :escape
    assert_no_selector "dialog"
    assert_equal 1, Tasks::Track.count

    click_link "Elimina tracking"
    within("dialog") { click_button "Elimina" }
    assert_text "Nessun tracking registrato"
    assert_equal 0, Tasks::Track.count
  end
end
