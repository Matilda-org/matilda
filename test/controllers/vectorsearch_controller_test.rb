# frozen_string_literal: true

require "test_helper"

class VectorsearchControllerTest < ActionController::TestCase
  tests VectorsearchController

  def setup
    setup_controller_test
  end

  # Replaces the OpenAI call with a canned answer and records the request,
  # so the endpoints are tested without network or API key.
  def with_ai_answer(answer)
    requests = []
    original = Vectorsearch.method(:ask)
    Vectorsearch.define_singleton_method(:ask) do |**kwargs|
      requests << kwargs
      answer.is_a?(Exception) ? raise(answer) : answer
    end
    yield requests
  ensure
    Vectorsearch.define_singleton_method(:ask, original)
  end

  test "chat" do
    matilda_controller_endpoint(:get, :chat)
  end

  test "chat shows a confirm button for each pending proposal and confirm_action runs it" do
    @user.users_policies.create!(policy: "tasks_create")
    tool = VectorsearchTools::ActionsTool.new(@user)
    tool.tasks_create({ user_id: @user.id, title: "From chat" })
    # stands in for Vectorsearch#send_message saving the answer with its proposals
    Vectorsearch.new(@user.id).send(:save_message_in_memory, "assistant", "Ti propongo di creare il task.", tool.proposals)

    get :chat
    assert_includes @response.body, "Conferma: crea il task «From chat»"

    assert_difference "Task.count", 1 do
      post :confirm_action, params: { action_id: tool.proposals.last[:id] }
    end
    assert_response :success
    assert_not_includes @response.body, "Conferma:"
    assert_includes @response.body, "Task «From chat» creato"
  end

  test "reject_action dismisses a pending proposal without executing it" do
    @user.users_policies.create!(policy: "tasks_create")
    tool = VectorsearchTools::ActionsTool.new(@user)
    tool.tasks_create({ user_id: @user.id, title: "Skip me" })
    Vectorsearch.new(@user.id).send(:save_message_in_memory, "assistant", "Ti propongo il task.", tool.proposals)

    assert_no_difference "Task.count" do
      post :reject_action, params: { action_id: tool.proposals.last[:id] }
    end
    assert_response :success
    assert_not_includes @response.body, "Conferma:"
    assert_includes @response.body, "Azione annullata"
  end

  test "empty chat tailors quick suggestions to user policies" do
    get :chat
    assert_not_includes @response.body, "comunicazioni CRM"
    assert_not_includes @response.body, "Crea un task per me"

    @user.update_policies([ "crm", "tasks_create" ])
    get :chat
    assert_includes @response.body, "comunicazioni CRM"
    assert_includes @response.body, "Crea un task per me"
  end

  test "chat renders answers as sanitized markdown with links" do
    Vectorsearch.new(@user.id).send(:save_message_in_memory, "assistant", "Vedi **[Progetto](/projects/show/1)** <script>alert(1)</script>")

    get :chat

    assert_includes @response.body, '<strong><a href="/projects/show/1">Progetto</a></strong>'
    assert_not_includes @response.body, "<script>alert(1)"
  end

  test "chat shows user messages as plain text" do
    Vectorsearch.new(@user.id).send(:save_message_in_memory, "user", "**non grassetto** <b>x</b>")

    get :chat

    assert_includes @response.body, "**non grassetto** &lt;b&gt;x&lt;/b&gt;"
  end

  test "send_message ignores blank messages" do
    post :send_message, params: { message: "   " }

    assert_response :success
    assert_empty Vectorsearch.new(@user.id).messages
  end

  test "communication_draft requires the crm policy" do
    communication = Communication.create!(contact: contacts(:one), campaign: campaigns(:one))

    post :communication_draft, params: { communication_id: communication.id }

    assert_response :forbidden
  end

  test "communication_draft drafts the first message from the communication context" do
    @user.users_policies.create!(policy: "crm")
    communication = Communication.create!(contact: contacts(:one), campaign: campaigns(:one))

    with_ai_answer("Gentile Contact One, ...") do |requests|
      post :communication_draft, params: { communication_id: communication.id }

      assert_response :success
      assert_equal "Gentile Contact One, ...", response.parsed_body["draft"]
      assert_includes requests.first[:instructions], "first message"
      assert_includes requests.first[:content], "Contact: Contact One"
      assert_includes requests.first[:content], "Campaign: Campaign One"
    end
  end

  test "communication_draft refuses closed communications" do
    @user.users_policies.create!(policy: "crm")
    communication = Communication.create!(contact: contacts(:one), campaign: campaigns(:one), status: :sent, sent_date: Date.today)
    communication.mark_closed("won", Date.today)

    post :communication_draft, params: { communication_id: communication.id }

    assert_response :unprocessable_entity
  end

  test "text_to_task returns only the task fields" do
    answer = { "title" => "Call Mario", "deadline" => "2026-10-20", "time_estimate_minutes" => 30, "user_id" => @user.id, "checklist" => [ "Prepare" ], "extra" => "x" }

    with_ai_answer(answer) do |requests|
      post :text_to_task, params: { text: "<div>Call Mario next week</div>" }

      assert_response :success
      assert_equal answer.except("extra"), response.parsed_body
      assert_equal "Call Mario next week", requests.first[:content]
      assert requests.first[:json]
    end
  end

  test "text_to_task needs a text" do
    post :text_to_task, params: { text: "" }

    assert_response :unprocessable_entity
  end

  test "text_to_contact sends text and image to the model" do
    image = Rack::Test::UploadedFile.new(StringIO.new("fake-png"), "image/png", original_filename: "card.png")

    with_ai_answer({ "name" => "Acme", "email" => "info@acme.test" }) do |requests|
      post :text_to_contact, params: { text: "Acme srl", image: image }

      assert_response :success
      assert_equal "Acme", response.parsed_body["name"]
      assert_equal "Acme srl", requests.first[:content]
      assert_equal "card.png", requests.first[:image].original_filename
    end
  end

  test "text_to_contact rejects files that are not images" do
    file = Rack::Test::UploadedFile.new(StringIO.new("%PDF"), "application/pdf", original_filename: "card.pdf")

    post :text_to_contact, params: { image: file }

    assert_response :unprocessable_entity
  end

  test "ai failures answer with a readable error" do
    with_ai_answer(StandardError.new("timeout")) do
      post :text_to_task, params: { text: "Call Mario" }

      assert_response :bad_gateway
      assert_match "riprova", response.parsed_body["error"]
    end
  end
end
