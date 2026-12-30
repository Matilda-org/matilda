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
  end

  test "dashboard puts the assigned tasks first and projects last" do
    get :show, params: { id: @user.id }

    assert_equal [ "Task assegnati", "Ore ultimi 7 giorni", "Progetti attivi" ], card_titles
    assert_select ".c-page-card__content.d-none[closed] #module-projects", count: 1
    assert_select "[data-page-card-default-open-value='true'] .c-page-card__content:not(.d-none):not([closed]) #module-tasks-assigned", count: 1
  end

  test "empty dashboard cards say what belongs there, only to their owner" do
    Task.update_all(completed: true)
    Projects::Member.delete_all
    @user.update!(dashboard_columns: %w[followed projects])

    get :show, params: { id: @user.id }
    assert_select "#module-tasks-assigned h3", text: "Nessun task da completare"
    assert_select "#module-tasks-followed h3", text: "Nessun task seguito"
    assert_select "#module-tasks-followed p", text: /Follower/
    assert_select "#module-projects h3", text: "Nessun progetto attivo"

    get :show, params: { id: @user.id, tasks_project_id: projects(:one).id }
    assert_select "#module-tasks-assigned h3", text: "Nessun task per questo progetto"

    grant_policy("users_show")
    get :show, params: { id: users(:two).id }
    assert_select "#module-projects-shared h3", text: "Nessun progetto in comune"
    assert_select "#module-projects-shared p", count: 0
  end

  test "the user chooses the second and third dashboard column" do
    get :show, params: { id: @user.id }
    assert_equal [ "Task assegnati", "Ore ultimi 7 giorni", "Progetti attivi" ], card_titles

    post :dashboard_columns_action, params: { columns: %w[projects unresolved] }
    assert_select "h3", text: "Dashboard aggiornata"
    get :show, params: { id: @user.id }
    assert_equal [ "Task assegnati", "Progetti attivi", "Da rispondere" ], card_titles
  end

  test "dashboard columns must be two, different and allowed" do
    [ %w[projects projects], %w[projects], %w[projects crm], %w[projects unknown], %w[projects tracks followed], nil ].each do |columns|
      post :dashboard_columns_action, params: { columns: columns }.compact
      assert_select ".alert-danger", text: "Scegli due colonne diverse"
      assert_nil @user.reload.dashboard_columns
    end
  end

  test "every dashboard column renders, and one no longer allowed gives way to the default" do
    grant_policy("posts_index", "crm")
    campaigns(:one).communications.create!(contact: contacts(:one))
    Post.create!(content: "Dash post")
    task = Task.create!(title: "Dash waiting", user: @user, accepted: true)
    task.tasks_comments.create!(content: "Question", user: users(:two))

    post :dashboard_columns_action, params: { columns: %w[crm posts] }
    get :show, params: { id: @user.id }
    assert_equal [ "Task assegnati", "CRM", "Bacheca" ], card_titles
    assert_select ".c-page-card", text: /Dash post/
    assert_select ".c-page-card", text: /#{campaigns(:one).name}/

    @user.users_policies.destroy_all
    Rails.cache.clear
    get :show, params: { id: @user.id }
    assert_equal [ "Task assegnati", "Ore ultimi 7 giorni", "Progetti attivi" ], card_titles

    post :dashboard_columns_action, params: { columns: %w[followed unresolved] }
    get :show, params: { id: @user.id }
    assert_equal [ "Task assegnati", "Task seguiti", "Da rispondere" ], card_titles
    assert_select "#module-tasks-unresolved .card-title", text: "Dash waiting", count: 1
  end

  test "tracks column sums the last 7 days per day and project" do
    task = Task.create!(title: "Tracked", user: @user, project: projects(:one), accepted: true)
    [ [ 0, 1800 ], [ 2, 5400 ], [ 8, 3600 ] ].each { |days_ago, duration| task.add_manual_track!(user: @user, date: Date.current - days_ago, duration: duration) }

    get :show, params: { id: @user.id }
    assert_select ".c-page-card .fs-4.fw-bold", text: "02h 00m"
    assert_select ".list-group-item", text: /#{projects(:one).name}\s+02h 00m/
  end

  test "a profile has fixed columns, with the tracked time only for who manages the users" do
    grant_policy("users_show")
    Projects::Member.delete_all
    other = Project.create!(name: "Not shared", code: "OTHER1", year: 2026)
    [ projects(:one), other ].each { |project| project.projects_members.create!(user: users(:two), role: "Dev") }
    projects(:one).projects_members.create!(user: @user, role: "Dev")

    get :show, params: { id: users(:two).id }
    assert_equal [ "Task assegnati", "Progetti in comune", "Altri progetti" ], card_titles
    assert_select "#module-projects-shared .c-card", count: 1, text: /#{projects(:one).name}/
    assert_select "#module-projects-others .c-card", count: 1, text: /Not shared/

    grant_policy("users_edit")
    Rails.cache.clear
    get :show, params: { id: users(:two).id }
    assert_equal [ "Task assegnati", "Ore ultimi 7 giorni", "Progetti attivi" ], card_titles
    assert_select "a", text: "Personalizza dashboard", count: 0
  end

  test "user menu lists only the actions the viewer can run" do
    grant_policy("users_show")
    get :show, params: { id: @user.id }
    assert_equal [ "Personalizza dashboard", "Connessione MCP", "Rigenera API Key" ], menu_actions

    grant_policy("users_edit")
    Rails.cache.clear
    get :show, params: { id: users(:two).id }
    assert_equal [ "Modifica profilo" ], menu_actions

    grant_policy("users_edit_policies", "users_edit_password", "users_destroy")
    Rails.cache.clear
    users(:two).update!(otp_enabled_at: Time.current)
    get :show, params: { id: users(:two).id }
    assert_equal [ "Modifica profilo", "Modifica permessi", "Rigenera password", "Reimposta 2FA", "Connessione MCP", "Rigenera API Key", "Elimina utente" ], menu_actions
  end

  test "a profile shows only the data the viewer may see" do
    grant_policy("users_show", "users_edit", "only_data_projects_as_member")
    Projects::Member.delete_all
    hidden = Project.create!(name: "Hidden project", code: "HIDDEN1", year: 2026)
    hidden.projects_members.create!(user: users(:two), role: "Dev")
    task = Task.create!(title: "Hidden task", user: users(:two), project: hidden, accepted: true)
    task.add_manual_track!(user: users(:two), date: Date.current, duration: 3600)

    get :show, params: { id: users(:two).id }
    assert_response :success
    assert_not_includes @response.body, "Hidden task"
    assert_not_includes @response.body, "Hidden project"
    assert_select "h3", text: "Nessuna ora tracciata"
  end

  test "mobile dashboard shortcuts stay outside the cards and follow the policies" do
    grant_policy("tasks_index")

    get :show, params: { id: @user.id }
    assert_select ".c-page-card nav[aria-label='Shortcuts']", count: 0
    assert_select "nav.d-md-none[aria-label='Shortcuts'] a", count: 4
    assert_select "nav[aria-label='Shortcuts'] a:not([hidden])", count: 1, text: /Task/
  end

  test "task cards count in the header and every frame reload updates the counter" do
    @user.update!(dashboard_columns: %w[followed projects])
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

  private

  def menu_actions
    css_select(".c-user-menu a").map { |link| link.text.strip }
  end

  def card_titles
    css_select(".c-page-card__header > span").map { |title| title.text.strip }
  end
end
