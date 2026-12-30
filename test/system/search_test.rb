require "application_system_test_case"

class SearchTest < ApplicationSystemTestCase
  setup { sign_in "projects_index", "projects_show", "tasks_index", "tasks_show" }

  test "the palette suggests while typing and the arrows open a result" do
    press [ :control, "k" ]
    assert_selector "#global-search:focus"

    press "Project One"
    assert_selector "#global-search-results [role=option]", text: "Project One"

    press :down
    assert_selector "[role=option].is-active[aria-selected=true]", text: "Project One"
    press :enter
    assert_current_path projects_show_path(projects(:one))
  end

  test "Enter without a highlighted result opens the results page" do
    press [ :control, "k" ]
    press "Task one", :enter

    assert_current_path search_results_path(q: "Task one"), ignore_query: false
    assert_selector "h1", text: "Ricerca"
    assert_link "Task one"
  end

  test "Esc and a click outside close the palette" do
    press [ :control, "k" ]
    assert_selector ".c-global-search__panel"
    press :escape
    assert_no_selector ".c-global-search__panel"

    find("#global-search").click
    assert_selector ".c-global-search__panel"
    find("h3", text: "Nessun progetto attivo").click
    assert_no_selector ".c-global-search__panel"
  end
end
