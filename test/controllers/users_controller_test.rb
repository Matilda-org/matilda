# frozen_string_literal: true

require "test_helper"

class UsersControllerTest < ActionController::TestCase
  tests UsersController

  def setup
    setup_controller_test
  end

  test "actions" do
    grant_policy("users_show", "users_create")
    user = users(:one)

    matilda_controller_action("create", "Nuovo utente")
    matilda_controller_action("edit", "Modifica profilo", user.id)
    matilda_controller_action("edit-policies", "Modifica permessi", user.id)
    matilda_controller_action("mcp", "Connessione MCP", user.id)
    matilda_controller_action("destroy", "Elimina utente", user.id)

    matilda_controller_action_invalid
  end

  test "index" do
    matilda_controller_endpoint(:get, :index,
      policy: "users_index"
    )
  end

  test "create_action" do
    matilda_controller_endpoint(:post, :create_action,
      params: { name: "Test", surname: "User", email: "create_test@example.com" },
      policy: "users_create",
      title: "Nuovo utente",
      feedback: "Utente creato"
    )

    assert_not_nil User.find_by(email: "create_test@example.com")
  end

  test "edit_action" do
    user = users(:one)

    matilda_controller_endpoint(:patch, :edit_action,
      params: { id: user.id, name: "Updated", surname: "User", email: "update_test@example.com", description: "A short bio" },
      policy: "users_edit",
      title: "Modifica profilo",
      feedback: "Profilo aggiornato"
    )

    user.reload
    assert_equal "Updated", user.name
    assert_equal "User", user.surname
    assert_equal "update_test@example.com", user.email
    assert_equal "A short bio", user.description
  end

  test "edit_policies_action" do
    user = users(:one)

    matilda_controller_endpoint(:patch, :edit_policies_action,
      params: { id: user.id, policies: [ "users_index", "users_edit" ] },
      policy: "users_edit_policies",
      title: "Modifica permessi",
      feedback: "Permessi utente aggiornati"
    )
  end

  test "destroy_action" do
    user = users(:two)

    matilda_controller_endpoint(:delete, :destroy_action,
      params: { id: user.id },
      policy: "users_destroy",
      title: "Elimina utente",
      feedback: "Utente eliminato"
    )

    assert_nil User.find_by(id: user.id)
  end

  test "reset_otp_action" do
    user = users(:two)
    old_version = user.session_version

    matilda_controller_endpoint(:post, :reset_otp_action,
      params: { id: user.id },
      policy: "users_edit_password",
      title: "Reimposta verifica in due passaggi",
      feedback: "Verifica in due passaggi reimpostata"
    )

    user.reload
    assert_not user.otp_enabled?
    assert_nil user.otp_secret
    assert_equal old_version + 1, user.session_version
  end

  test "mcp modal shows endpoint and auth without leaking existing api key, while regenerate shows new key once" do
    existing_key = @user.api_key

    get :actions, params: { type: "mcp", id: @user.id }
    assert_response :success
    assert_includes @response.body, "/mcp"
    assert_includes @response.body, "Authorization: Bearer"
    assert_not_includes @response.body, "mcpServers"
    assert_not_includes @response.body, existing_key

    post :regenerate_api_key_action, params: { id: @user.id, confirm: "RIGENERA" }
    assert_response :success
    @user.reload
    assert_not_equal existing_key, @user.api_key
    assert_includes @response.body, @user.api_key
    assert_includes @response.body, "/mcp"
  end

  test "dashboard groups assigned tasks by deadline and hides empty groups" do
    Task.create!(title: "Dash overdue", user: @user, deadline: Date.today - 2, accepted: true)
    Task.create!(title: "Dash upcoming", user: @user, project: projects(:one), deadline: Date.today + 2, accepted: true)
    Task.create!(title: "Dash no deadline", user: @user, accepted: true)

    get :show, params: { id: @user.id }

    assert_response :success
    assert_select "turbo-frame#module-tasks-assigned" do
      assert_select "section[aria-label='Scaduti']", text: /Dash overdue/
      assert_select "section[aria-label='Prossimi']", text: /Dash upcoming/
      assert_select "section[aria-label='Senza scadenza']", text: /Dash no deadline/
      assert_select "section[aria-label='Oggi']", count: 0
      assert_select "select[name='tasks_project_id'] option", text: projects(:one).name
    end
    assert_select "turbo-frame#module-tasks-followed"
  end

  test "dashboard search is driven by the navbar field only" do
    get :show, params: { id: @user.id }
    assert_select "input[name='search']", count: 1
    assert_select "#dashboard-search", text: /Risultati per/, count: 0

    get :show, params: { id: @user.id, search: "progetto" }
    assert_select "input[name='search']", count: 1
    assert_select "#global-search[value='progetto']", count: 1
    assert_select "#dashboard-search", text: /Risultati per “progetto”/
    assert_select "#dashboard-search a[href='#{users_show_path(@user.id)}']", text: /Annulla ricerca/
  end

  test "dashboard projects card counts the active projects, not the search results" do
    get :show, params: { id: @user.id }
    count = @user.projects_as_member.not_archived.count
    assert_select "#dashboard-search .c-page-card__header", text: /Progetti attivi\s+#{count}/

    get :show, params: { id: @user.id, search: "progetto" }
    assert_select "#dashboard-search .c-page-card__header .badge", count: 0
  end

  test "dashboard puts the assigned tasks first and projects last, a search on top" do
    card_titles = -> { css_select(".c-page-card__header").map { |header| header.text.squish[/\A\D+/].strip } }

    get :show, params: { id: @user.id }
    assert_equal [ "Task assegnati", "Task seguiti", "Progetti attivi" ], card_titles.call
    assert_select "#dashboard-search .c-page-card__content.d-none[closed]", count: 1
    assert_select "[data-page-card-default-open-value='true'] .c-page-card__content:not(.d-none):not([closed]) #module-tasks-assigned", count: 1
    assert_select ".c-page-card__content.d-none[closed] #module-tasks-followed", count: 1

    get :show, params: { id: @user.id, search: "progetto" }
    assert_equal [ "Ricerca", "Task assegnati", "Task seguiti" ], card_titles.call
    assert_select "#dashboard-search .c-page-card__content[always-open]:not(.d-none)", count: 1
  end

  test "mobile dashboard shortcuts stay outside the cards and follow the policies" do
    grant_policy("tasks_index")

    get :show, params: { id: @user.id }
    assert_select ".c-page-card nav[aria-label='Shortcuts']", count: 0
    assert_select "nav.d-md-none[aria-label='Shortcuts'] a", count: 4
    assert_select "nav[aria-label='Shortcuts'] a:not([hidden])", count: 1, text: /Task/
  end

  test "task cards count in the header and every frame reload updates the counter" do
    get :show, params: { id: @user.id }
    count = @user.tasks.not_completed.count
    assert_select ".c-page-card__header #module-tasks-assigned-counter", text: count.to_s
    assert_select ".c-page-card__header #module-tasks-followed-counter", count: 1
    assert_select "turbo-frame#module-tasks-assigned > turbo-stream[action='update'][target='module-tasks-assigned-counter']", count: 1
  end

  test "header shows the add task shortcut only on the dashboard" do
    grant_policy("users_show", "users_edit", "tasks_create")
    shortcut = "turbo-frame#page-header a.d-md-none[aria-label='Aggiungi task']:not([hidden])"

    get :show, params: { id: @user.id }
    assert_select shortcut, count: 1

    get :show, params: { id: users(:two).id }
    assert_response :success
    assert_select shortcut, count: 0
  end
end
