require "application_system_test_case"

class AssistantTest < ApplicationSystemTestCase
  setup do
    Setting.set("vectorsearch_openai_key", "sk-test")
    sign_in
    click_button "Apri assistente virtuale"
    assert_selector "#vectorsearch-message:focus"
  end

  test "Enter sends the message and the answer shows up" do
    with_chat_answer("Hai **due** task in scadenza.") do
      press "Cosa scade?", :enter
      assert_selector ".vectorsearch__chat-row--assistant strong", text: "due"
    end

    assert_selector ".vectorsearch__chat-row--user", text: "Cosa scade?", count: 1
    assert_field "Messaggio per l'assistente", with: ""
  end

  test "Esc closes the confirmation first, then the panel" do
    click_link "Cancella conversazione"
    assert_selector "dialog"

    press :escape
    assert_no_selector "dialog"
    assert_selector ".vectorsearch__content.is-open"

    press :escape
    assert_no_selector ".vectorsearch__content.is-open"
  end
end
