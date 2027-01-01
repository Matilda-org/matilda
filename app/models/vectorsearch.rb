class Vectorsearch
  # Cheapest current OpenAI tier: newer and cheaper than gpt-5.4-nano, still good at tool calling.
  CHAT_MODEL = "gpt-6-luna"

  attr_reader :user_id

  # Models that reject reasoning effort "none" although the RubyLLM registry still lists it
  ALWAYS_REASONING = /mistral-large-4/

  # RubyLLM caps the Anthropic models missing from its registry at 4096 tokens
  ANTHROPIC_MAX_OUTPUT_TOKENS = 32_000

  # Whether the AI features can be shown and used
  def self.configured?
    Service.current.configured?
  end

  # Shared chat for the assistant and the extraction helpers, with the service
  # chosen in the settings. Reasoning stays off where the model allows it: the
  # answers are short and it would only add latency and cost.
  def self.chat(temperature:)
    service = Service.current
    chat = service.chat
    reasoning_off = reasoning_off_options(chat)

    chat.with_thinking(false) if reasoning_off
    chat.with_temperature(temperature) if temperature_supported?(service, chat.model, reasoning_off)
    chat.with_max_output_tokens(ANTHROPIC_MAX_OUTPUT_TOKENS) if service.provider == "anthropic" && !chat.model.max_output_tokens
    chat
  end

  # Single-shot request for the form helpers: no tools, so no loop.
  # image is an uploaded file sent along with the text.
  # With json: true the answer is returned parsed: the instructions must ask for a JSON object.
  def self.ask(instructions:, content:, image: nil, json: false, temperature: 0.25)
    chat = chat(temperature: temperature).with_instructions(instructions)
    # only the OpenAI Responses API has this format: the other services follow the instructions
    chat.with_provider_options(text: { format: { type: "json_object" } }) if json && Service.current.openai?

    answer = chat.ask(content, with: image).content
    json ? parse_json(answer) : answer.to_s.strip
  end

  # Without a forced format models often wrap the object in a ```json block or a sentence
  def self.parse_json(answer)
    JSON.parse(answer.to_s[/\{.*\}/m].to_s)
  end

  # RubyLLM raises when it does not know how to turn reasoning off for the model:
  # tried on a copy, since the setting cannot be taken back.
  def self.reasoning_off_options(chat)
    return if chat.model.id.match?(ALWAYS_REASONING)

    chat.dup.with_thinking(false).thinking
  rescue ArgumentError
    nil
  end
  private_class_method :reasoning_off_options

  # Recent reasoning models refuse the temperature, and nothing is known about the
  # models missing from the registry: in doubt it is left out. OpenAI accepts it with
  # reasoning off, whatever the registry says; Google asks to remove it from every request.
  def self.temperature_supported?(service, model, reasoning_off)
    return false if service.provider == "gemini"
    return true if service.openai? && reasoning_off&.dig(:effort) == :none

    model.metadata[:temperature] == true
  end
  private_class_method :temperature_supported?

  # Inside the user's namespace, so clear_messages drops pending proposals too
  # and a user can never confirm someone else's proposal.
  def self.action_cache_key(user_id, action_id)
    "Vectorsearch/#{user_id}/action_#{action_id}"
  end

  # Builds the MCP client bound to the user for the portal chat assistant.
  def self.mcp_client(user)
    Mcp::Client.new(user: user, propose_writes: true)
  end

  def initialize(user_id)
    @user_id = user_id
  end

  def user
    @user ||= User.find(@user_id)
  end

  def messages
    @messages ||= ((0..last_message_index).to_a.reverse.map do |index|
      Rails.cache.read("Vectorsearch/#{@user_id}/message_#{index}")
    end).reject(&:nil?).reverse
  end

  def last_message_index
    @last_message_index ||= Rails.cache.fetch("Vectorsearch/#{@user_id}/last_message_index") do
      0
    end
  end

  # Operations
  ##

  def send_message(content)
    content = content.to_s.strip
    return false if content.empty?

    # save user message in memory
    save_message_in_memory("user", content)
    send_ui_update

    # send custom message if the AI service is not configured
    unless Vectorsearch.configured?
      save_message_in_memory("assistant", no_api_key_message)
      send_ui_update
      return false
    end

    # get response message from bot response
    response_content = nil
    mcp_client = Vectorsearch.mcp_client(self.user)
    begin
      chat = Vectorsearch.chat(temperature: 0.7)
        .with_instructions(prompt_template.gsub("{{user_complete_name}}", self.user.complete_name).gsub("{{user_id}}", self.user.id.to_s).gsub("{{date}}", Date.today.strftime("%d/%m/%Y")))
        .with_mcp(mcp_client)
        .with_tools(*VectorsearchTools::BrowserWebTool.new.ruby_llm_tools)

      # history without the new message, which ask sends
      *history, last = messages
      history.each { |message| chat.add_message(role: message[:role], content: message[:content].to_s) if message[:content].present? }

      response_content = chat.ask(last[:content]).content
      raise "empty answer from the model" if response_content.blank?
    rescue StandardError => e
      Rails.logger.error("Error in Vectorsearch#send_message: #{e.message}")
      Rails.logger.error(e.backtrace.join("\n"))
      response_content = "Mi dispiace, non sono riuscito a trovare una risposta a causa di un errore interno."
    ensure
      mcp_client.close
    end

    # save assistant message in memory, with the proposals to confirm
    save_message_in_memory("assistant", response_content, mcp_client.proposals)
    send_ui_update

    true
  end

  def pending_action?(action_id)
    Rails.cache.exist?(Vectorsearch.action_cache_key(@user_id, action_id))
  end

  # Runs an action proposed by the assistant. No AI call: the click is the trigger.
  def confirm_action(action_id)
    key = Vectorsearch.action_cache_key(@user_id, action_id)
    action = Rails.cache.read(key)
    # only the request that deletes the entry runs it, so a double click runs it once
    return false unless action && Rails.cache.delete(key)

    result = VectorsearchTools::ActionsTool.new(user).execute(action[:type], action[:data])
    # in the history so the assistant knows the outcome in the next messages
    save_message_in_memory("assistant", result)
    send_ui_update

    true
  end

  # Dismisses a pending action proposal without running it.
  def reject_action(action_id)
    key = Vectorsearch.action_cache_key(@user_id, action_id)
    action = Rails.cache.read(key)
    return false unless action && Rails.cache.delete(key)

    save_message_in_memory("assistant", "Azione annullata: #{action[:label]}.")
    send_ui_update

    true
  end

  def clear_messages
    Rails.cache.delete_matched("Vectorsearch/#{@user_id}/*")
    @last_message_index = nil
    @messages = nil

    send_ui_update

    true
  end

  private

  def save_message_in_memory(role, content, actions = [])
    Rails.cache.write("Vectorsearch/#{@user_id}/message_#{last_message_index + 1}", { role: role, content: content, actions: actions, at: Time.current }, expires_in: 7.days)
    Rails.cache.write("Vectorsearch/#{@user_id}/last_message_index", last_message_index + 1)
    @last_message_index = nil
    @messages = nil
  end

  def send_ui_update
    Turbo::StreamsChannel.broadcast_replace_to "vectorsearch_#{@user_id}", target: "vectorsearch_#{@user_id}_chat", partial: "layouts/application/vectorsearch__chat", locals: { vectorsearch: self }
  end

  def no_api_key_message
    "Ciao, sono l'**Assistente Virtuale**. Per utilizzarmi devi prima configurare il servizio AI nelle impostazioni di Matilda 🙂"
  end

  def prompt_template
    "
    Sei un assistente virtuale di nome Matilda che fornisce informazioni sui dati registrati in un software di Project management.\n
    Il software gestisce i progetti e i task ad esso associati.\n
    Le attività sono gestite tramite board che possono contenere i task o i progetti stessi.\n
    Il software ha anche un CRM: contatti (clienti e potenziali clienti), campagne e comunicazioni (un contatto dentro una campagna, con stato da inviare, inviata, persa o presa).\n
    Stai chattando con l'utente di nome {{user_complete_name}}. Il suo ID è: {{user_id}}.\n
    Oggi è il giorno {{date}}.\n
    Le azioni che modificano i dati vengono solo proposte: l'utente le esegue con il pulsante Conferma. Non dire mai che un'azione è stata eseguita finché l'utente non la conferma.\n
    Rispondi in modo naturale e formale, in modo conciso. Puoi utilizzare emoji per esprimere emozioni.\n
    Puoi usare markdown leggero: **grassetto**, elenchi puntati e link. Non inviare codice né tabelle.\n
    Quando citi un elemento di cui conosci l'ID, collegalo con un link markdown al suo percorso relativo: progetti /projects/show/ID, task /tasks/show/ID, board /procedures/show/ID, contatti /contacts/show/ID, campagne /campaigns/show/ID, utenti /users/show/ID.\n
    ".strip
  end
end
