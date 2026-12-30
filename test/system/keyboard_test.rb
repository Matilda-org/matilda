require "application_system_test_case"

class KeyboardTest < ApplicationSystemTestCase
  test "Enter saves the task title in place, Esc cancels" do
    sign_in "tasks_index", "tasks_show", "tasks_edit"
    visit tasks_show_path(tasks(:one))

    click_button "Modifica titolo: Task one"
    fill_in "Titolo", with: "Never saved"
    press :escape
    assert_button "Modifica titolo: Task one"
    assert_no_field "Titolo"

    click_button "Modifica titolo: Task one"
    fill_in "Titolo", with: "Task renamed"
    press :enter
    assert_button "Modifica titolo: Task renamed"
    assert_equal "Task renamed", tasks(:one).reload.title
  end

  test "Ctrl or Cmd with Enter sends a comment, Enter alone goes to a new line" do
    sign_in "tasks_index", "tasks_show", "tasks_comment"
    visit tasks_show_path(tasks(:one))

    { control: "With ctrl", meta: "With cmd" }.each do |modifier, text|
      find("[name=content]").click
      press text, :enter, "second line"
      assert_field "content", with: "#{text}\nsecond line"
      press [ modifier, :enter ]
      assert_field "content", with: ""
      assert_text text
    end
    assert_equal 2, tasks(:one).tasks_comments.count
  end

  test "Esc leaves the selection mode of an index" do
    sign_in "projects_index", "projects_archive"
    visit projects_path

    click_button "Seleziona"
    check "Seleziona Project One"
    assert_text "1 selezionato"
    press :escape
    assert_button "Seleziona"
    assert_no_text "1 selezionato"
  end
end
