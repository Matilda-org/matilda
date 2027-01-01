# frozen_string_literal: true

require "test_helper"

class SettingsControllerTest < ActionController::TestCase
  tests SettingsController

  def setup
    setup_controller_test
  end

  test "index" do
    matilda_controller_endpoint(:get, :index,
      policy: "settings"
    )
  end

  test "edit_infos_action" do
    matilda_controller_endpoint(:post, :edit_infos_action,
      params: {
        infos_company_name: "New Company",
        infos_company_website: "https://newcompany.com",
        infos_company_vat: "NEWVAT123",
        infos_company_email: "info@newcompany.com",
        infos_company_pec: "pec@newcompany.com"
      },
      policy: "settings",
      redirect: settings_path
    )

    assert_equal "New Company", Setting.get("infos_company_name")
    assert_equal "https://newcompany.com", Setting.get("infos_company_website")
    assert_equal "NEWVAT123", Setting.get("infos_company_vat")
    assert_equal "info@newcompany.com", Setting.get("infos_company_email")
    assert_equal "pec@newcompany.com", Setting.get("infos_company_pec")
  end

  test "edit_functionalities_action" do
    matilda_controller_endpoint(:post, :edit_functionalities_action,
      params: {
        functionalities_task_acceptance: 1
      },
      policy: "settings",
      redirect: settings_path
    )

    assert_equal true, Setting.get("functionalities_task_acceptance")
  end

  test "edit_vectorsearch_action" do
    matilda_controller_endpoint(:post, :edit_vectorsearch_action,
      params: {
        vectorsearch_openai_key: "newopenaikey123"
      },
      policy: "settings",
      redirect: settings_path
    )

    assert_equal "newopenaikey123", Setting.get("vectorsearch_openai_key")
  end

  test "edit_vectorsearch_action changes service only with a new key" do
    grant_policy("settings")
    save_service(vectorsearch_openai_key: "sk-old")

    save_service(vectorsearch_provider: "anthropic", vectorsearch_model: "claude-opus-5", vectorsearch_openai_key: " ")
    assert_response :unprocessable_entity
    assert_select "turbo-frame#form_vectorsearch .invalid-feedback", text: /Chiave API/
    assert_service "openai", nil, "sk-old", nil

    save_service(vectorsearch_provider: "anthropic", vectorsearch_model: "claude-opus-5", vectorsearch_openai_key: "sk-new")
    assert_redirected_to settings_path
    assert_service "anthropic", nil, "sk-new", "claude-opus-5"
  end

  test "edit_vectorsearch_action asks for the key again when only the URL changes" do
    grant_policy("settings")
    custom = { vectorsearch_provider: "openai_compatible", vectorsearch_model: "llama" }
    save_service(**custom, vectorsearch_api_base: "https://a.example.com/v1", vectorsearch_openai_key: "sk-a")

    save_service(**custom, vectorsearch_api_base: "https://b.example.com/v1", vectorsearch_openai_key: "")
    assert_response :unprocessable_entity
    assert_service "openai_compatible", "https://a.example.com/v1", "sk-a", "llama"

    save_service(**custom, vectorsearch_api_base: "https://b.example.com/v1", vectorsearch_openai_key: "sk-b")
    assert_service "openai_compatible", "https://b.example.com/v1", "sk-b", "llama"
  end

  test "edit_vectorsearch_action keeps the key when the service does not change" do
    grant_policy("settings")
    custom = { vectorsearch_provider: "openai_compatible", vectorsearch_api_base: "https://a.example.com/v1" }
    save_service(**custom, vectorsearch_model: "llama", vectorsearch_openai_key: "sk-a")

    save_service(**custom, vectorsearch_api_base: "https://a.example.com/v1/chat/completions", vectorsearch_model: "qwen", vectorsearch_openai_key: "")
    assert_redirected_to settings_path
    assert_service "openai_compatible", "https://a.example.com/v1", "sk-a", "qwen"

    # back to OpenAI: URL and model are emptied
    save_service(vectorsearch_provider: "openai", vectorsearch_api_base: "https://a.example.com/v1", vectorsearch_model: "", vectorsearch_openai_key: "sk-o")
    assert_service "openai", nil, "sk-o", nil
  end

  test "edit_vectorsearch_action saves nothing when a field is invalid" do
    grant_policy("settings")
    save_service(vectorsearch_openai_key: "sk-old")

    [
      { vectorsearch_provider: "unknown", vectorsearch_model: "m" },
      { vectorsearch_provider: "gemini", vectorsearch_model: "" },
      { vectorsearch_provider: "openai_compatible", vectorsearch_model: "m", vectorsearch_api_base: "ftp://a.example.com" },
      { vectorsearch_provider: "openai_compatible", vectorsearch_model: "m", vectorsearch_api_base: "" }
    ].each do |params|
      save_service(**params, vectorsearch_openai_key: "sk-secret")
      assert_response :unprocessable_entity
      assert_select ".is-invalid ~ .invalid-feedback"
      assert_not_includes @response.body, "sk-secret"
      assert_service "openai", nil, "sk-old", nil
    end
  end

  test "the form never contains the key and follows the changes" do
    grant_policy("settings")
    get :index
    assert_select "#vectorsearch_openai_key[placeholder='Incolla la chiave']"

    save_service(vectorsearch_openai_key: "sk-secret", vectorsearch_model: "gpt-6-sol")
    get :index
    assert_not_includes @response.body, "sk-secret"
    assert_select "#vectorsearch_openai_key[placeholder^='Chiave già presente']:not([value])"
    assert_select "#vectorsearch_model[value='gpt-6-sol']"
  end

  test "reset removes the whole AI service" do
    grant_policy("settings")
    save_service(vectorsearch_provider: "xai", vectorsearch_model: "grok-4.6", vectorsearch_openai_key: "sk-x")
    assert Vectorsearch.configured?

    post :reset_action, params: { key: "vectorsearch" }
    assert_not Vectorsearch.configured?
    assert_service "openai", nil, nil, nil
  end

  test "edit_slack_action" do
    matilda_controller_endpoint(:post, :edit_slack_action,
      params: {
        slack_bot_user_oauth_token: "newslacktoken123",
        slack_verification_token: "newverificationtoken123"
      },
      policy: "settings",
      redirect: settings_path
    )

    assert_equal "newslacktoken123", Setting.get("slack_bot_user_oauth_token")
    assert_equal "newverificationtoken123", Setting.get("slack_verification_token")
  end

  test "reset_action" do
    Setting.set("infos_company_name", "To Be Reset")
    matilda_controller_endpoint(:post, :reset_action,
      params: { key: "infos_company" },
      policy: "settings",
      redirect: settings_path
    )

    assert_nil Setting.get("infos_company_name")
  end

  private

  def save_service(**params)
    post :edit_vectorsearch_action, params: params
  end

  def assert_service(provider, api_base, api_key, model)
    service = Vectorsearch::Service.current
    assert_equal [ provider, api_base, api_key, model ], [ service.provider, service.api_base, service.api_key, service.model ]
  end
end
