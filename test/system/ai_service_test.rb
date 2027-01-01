require "application_system_test_case"

class AiServiceTest < ApplicationSystemTestCase
  setup do
    Setting.set("vectorsearch_openai_key", "sk-old")
    sign_in "settings"
    visit settings_path
  end

  test "the form follows the chosen provider" do
    assert_no_field "URL del servizio"
    assert_selector "#vectorsearch_model[list=ai-models-openai][placeholder='Predefinito: #{Vectorsearch::CHAT_MODEL}']:not([required])"

    fill_in "Modello", with: "gpt-6-sol"
    select "Anthropic", from: "Fornitore"
    assert_no_field "URL del servizio"
    assert_field "Modello", with: ""
    assert_selector "#vectorsearch_model[list=ai-models-anthropic][required]"

    select "Altro (compatibile OpenAI)", from: "Fornitore"
    assert_selector "#vectorsearch_api_base[required]"
  end

  test "a new service needs its key, then it is saved" do
    select "Altro (compatibile OpenAI)", from: "Fornitore"
    fill_in "URL del servizio", with: "https://ai.example.com/v1/"
    fill_in "Modello", with: "llama"
    submit
    assert_text "Chiave API non può essere lasciato in bianco"
    assert_field "URL del servizio", with: "https://ai.example.com/v1"
    assert_field "Modello", with: "llama"

    fill_in "Chiave API", with: "sk-new"
    submit
    assert_no_text "Chiave API non può essere lasciato in bianco"
    assert_field "Chiave API", with: "", placeholder: /già presente/

    service = Vectorsearch::Service.current
    assert_equal [ "https://ai.example.com/v1", "sk-new", "llama" ], [ service.api_base, service.api_key, service.model ]
  end

  private

  def submit
    within("#form_vectorsearch") { click_button "Conferma" }
  end
end
