# frozen_string_literal: true

require "test_helper"

class SearchControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    Rails.cache.clear
  end

  test "requires login" do
    get search_path(q: "Task")

    assert_redirected_to authentication_login_path(redirect: search_path)
  end

  test "returns grouped results with a link to the full search" do
    sign_in_as(@user)

    get search_path(q: "task one")

    assert_response :success
    assert_includes @response.body, 'id="global-search-results"'
    assert_includes @response.body, "global-search-option-tasks-#{tasks(:one).id}"
    assert_includes @response.body, "Vedi tutti i risultati"
    assert_includes @response.body, search_results_path(q: "task one")
  end

  test "offers the archived projects when nothing else matches" do
    projects(:one).update_columns(name: "Vecchio portale", archived: true)
    sign_in_as(@user)

    get search_path(q: "vecchio")
    assert_select ".c-global-search__option", count: 1, text: /Cerca anche nei progetti archiviati/

    get search_results_path(q: "vecchio")
    assert_select "section[aria-labelledby='search-results-projects_archived'] a", count: 1, text: /Vecchio portale/
  end

  test "asks for more characters below the minimum length" do
    sign_in_as(@user)

    get search_path(q: "ta")

    assert_response :success
    assert_includes @response.body, "Digita almeno 3 caratteri"
    assert_not_includes @response.body, tasks(:one).title
  end

  test "shows the user's recent searches only while the field is empty" do
    @user.log_search("hotel")
    @user.log_search("boss")
    users(:two).log_search("private")
    sign_in_as(@user)

    get search_path(q: "")
    assert_select "a.c-global-search__option--recent", count: 2
    assert_select "a.c-global-search__option--recent[href='#{search_results_path(q: "boss")}'][data-turbo-prefetch='false']", text: /boss/
    assert_not_includes @response.body, "private"

    get search_path(q: "ho")
    assert_select "a.c-global-search__option--recent", count: 0
    assert_includes @response.body, "Digita almeno 3 caratteri"
  end

  test "results page lists every match, keeps the query in the navbar and logs it" do
    sign_in_as(@user)

    get search_results_path(q: "task one")

    assert_response :success
    assert_select "h1", text: "Ricerca"
    assert_select "#global-search[name='q'][value='task one']", count: 1
    assert_select "section[aria-labelledby='search-results-tasks'] a[href='#{tasks_actions_path(type: "show", id: tasks(:one).id)}'][data-turbo-frame='action']", text: /#{tasks(:one).title}/
    assert_equal [ "task one" ], @user.users_logs.search.pluck(:value)
  end

  test "results page explains an empty or too short search without logging it" do
    sign_in_as(@user)

    get search_results_path(q: "zzzzz")
    assert_select "h3", text: "Nessun risultato per “zzzzz”"

    get search_results_path(q: "ta")
    assert_select "h3", text: /Digita almeno 3 caratteri/
    assert_empty @user.users_logs.search
  end

  test "results page requires login" do
    get search_results_path(q: "task")

    assert_redirected_to authentication_login_path(redirect: search_results_path)
  end

  test "members-only users don't find tasks of other projects" do
    tasks(:one).update_columns(project_id: projects(:one).id, user_id: users(:two).id)
    grant(@user, "only_data_projects_as_member")
    sign_in_as(@user)

    get search_path(q: tasks(:one).title)

    assert_response :success
    assert_not_includes @response.body, "global-search-option-tasks-#{tasks(:one).id}"
  end

  test "credentials need the credentials policy" do
    sign_in_as(@user)
    get search_path(q: credentials(:one).name)
    assert_not_includes @response.body, "global-search-option-credentials-#{credentials(:one).id}"

    grant(@user, "credentials_index")
    get search_path(q: credentials(:one).name)
    assert_includes @response.body, "global-search-option-credentials-#{credentials(:one).id}"
  end

  private

  def grant(user, *policies)
    policies.each { |policy| user.users_policies.create!(policy: policy) }
  end
end
