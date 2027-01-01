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

  test "a late update never hides a newer answer" do
    ask("Cosa scade?", answer: "**due** task")

    page.execute_script("addEventListener('turbo:before-stream-render', () => { document.body.dataset.late = 'arrived' })")
    old_chat = Vectorsearch.new(@user.id)
    old_chat.define_singleton_method(:messages) { [] }
    travel_to(1.minute.ago) { old_chat.send(:send_ui_update) }

    assert_selector "body[data-late=arrived]"
    page.evaluate_async_script("setTimeout(arguments[0], 200)") # Turbo renders after a repaint
    assert_selector ".vectorsearch__chat-row--assistant strong", text: "due"
  end

  test "the answer shows up even when its live update is lost" do
    ask("Cosa scade?", answer: "**due** task")
    page.execute_script("addEventListener('turbo:before-stream-render', (e) => e.preventDefault(), true)")

    ask("E domani?", answer: "**tre** task")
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

  test "on a phone it fills the screen, without suggestions nor keyboard" do
    assert_button "Riassumimi lo stato dei progetti attivi"
    emulate_phone
    visit current_path
    click_button "Apri assistente virtuale"

    assert_text "Come posso aiutarti oggi?"
    assert_no_button "Riassumimi lo stato dei progetti attivi"
    assert_no_selector "#vectorsearch-message:focus"
    assert_equal [ 375, 667 ], page.evaluate_script("(({ offsetWidth, offsetHeight }) => [offsetWidth, offsetHeight])(document.querySelector('.vectorsearch__content .card'))")

    # a long answer scrolls inside the chat: the composer stays on screen
    ask("Cosa scade?", answer: "**due** task\n\n#{"- voce\n" * 60}")
    assert_selector "#vectorsearch-message:not([readonly])"
    assert_no_selector "#vectorsearch-message:focus"
    assert page.evaluate_script("document.querySelector('#vectorsearch-message').getBoundingClientRect().bottom <= 667")
    assert page.evaluate_script("(({ scrollHeight, clientHeight }) => scrollHeight > clientHeight)(document.querySelector('.vectorsearch__chat'))")
  ensure
    browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  private

  def browser
    page.driver.browser
  end

  def emulate_phone
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 375, height: 667, deviceScaleFactor: 2, mobile: true)
    browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true)
  end

  def ask(question, answer:)
    with_chat_answer(answer) do
      find_field("Messaggio per l'assistente").send_keys(question, :enter)
      assert_selector ".vectorsearch__chat-row--assistant strong", text: answer[/\*\*(.+)\*\*/, 1]
    end
  end
end
