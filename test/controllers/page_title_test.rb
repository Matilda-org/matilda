# frozen_string_literal: true

require "test_helper"

class PageTitleTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @project = projects(:one)
    Rails.cache.clear
  end

  test "the tab shows the record name, also when the action is cached" do
    @project.update_columns(name: "Caffè \"Rossi\" & <Figli>")
    @user.users_policies.create!(policy: "projects_show")
    sign_in_as(@user)

    with_action_caching do
      2.times do
        get projects_show_path(@project)
        assert_select "title", text: "Caffè \"Rossi\" & <Figli> - Matilda"
        assert_select "h1", text: @project.complete_code
      end
    end
  end

  test "the tab does not name a record the user cannot open" do
    sign_in_as(@user)

    get projects_show_path(@project)

    assert_no_match @project.name, css_select("title").text
  end

  test "the dashboard and the pages without a header keep their own title" do
    get authentication_login_path
    assert_select "title", text: "Matilda"

    sign_in_as(@user)
    get users_show_path(@user)
    assert_select "title", text: "Dashboard - Matilda"
  end

  private

  def with_action_caching
    ActionController::Base.perform_caching = true
    yield
  ensure
    ActionController::Base.perform_caching = false
  end
end
