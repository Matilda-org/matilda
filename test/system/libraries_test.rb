require "application_system_test_case"

# The JS libraries served by the app itself (vendor/javascript), used as the user does
class LibrariesTest < ApplicationSystemTestCase
  test "the calendar filter opens its date picker" do
    sign_in "tasks_index"
    visit tasks_path(view: "calendar")

    first(".form-control.input").click
    assert_selector ".flatpickr-calendar.open .flatpickr-day"
  end

  test "a card is dragged to another column of the board" do
    board = Procedure.create!(name: "Board", resources_type: "tasks")
    todo, done = %w[Todo Done].map { |title| board.procedures_statuses.create!(title: title) }
    item = board.procedures_items.create!(procedures_status: todo, resource: tasks(:one))
    sign_in "procedures_index", "procedures_show", "procedures_edit", "tasks_index", "tasks_show"
    visit procedures_show_path(board)

    columns = all("[data-kanban-target=container]", count: 2)
    drag columns.first.find("button.kanban_controller-move-button"), columns.last

    within(columns.last) { assert_text "Task one" }
    assert_equal done, wait_for { item.reload.procedures_status if item.reload.procedures_status == done }
  end

  test "a copy button copies its field and says so" do
    sign_in
    page.driver.browser.execute_cdp("Browser.grantPermissions", permissions: %w[clipboardReadWrite clipboardSanitizedWrite])
    click_button "Apri menu utente"
    click_link "Connessione MCP"

    click_button "Copia"
    assert_button "Copiato"
    assert_equal find("#mcp-endpoint-url").value, evaluate_async_script("navigator.clipboard.readText().then(arguments[0])")
    assert_button "Copia", exact: true
  end

  private

  # In small steps: SortableJS starts and moves on pointer movement
  def drag(from, to)
    page.driver.browser.action
        .move_to(from.native).click_and_hold.move_by(10, 10)
        .move_to(to.native).move_by(5, 5).release.perform
  end

  def wait_for
    page.document.synchronize(5, errors: [ Minitest::Assertion ]) { yield || raise(Minitest::Assertion, "Still waiting") }
  end
end
