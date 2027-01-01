# AI service chosen in the settings: provider, base URL, API key and model.
#
# It reads the settings with a single query instead of Setting.get: the cache holds
# them one by one and belongs to each process, so after a change a key could be
# paired with the previous provider and reach the wrong service.
class Vectorsearch::Service
  include ActiveModel::Model

  # slug: RubyLLM provider, when different from the key
  # protocol: overrides the default one of the provider
  PROVIDERS = {
    "openai" => { label: "OpenAI" },
    "anthropic" => { label: "Anthropic" },
    "gemini" => { label: "Google Gemini" },
    "mistral" => { label: "Mistral" },
    "deepseek" => { label: "DeepSeek" },
    "xai" => { label: "xAI" },
    "openrouter" => { label: "OpenRouter" },
    "ollama_cloud" => { label: "Ollama Cloud" },
    # most compatible services only implement chat completions, not the Responses API
    "openai_compatible" => { label: "Altro (compatibile OpenAI)", slug: "openai", protocol: :chat_completions }
  }.freeze

  # The key keeps the name it had when OpenAI was the only provider: existing
  # installations work without a data migration.
  SETTINGS = {
    provider: "vectorsearch_provider",
    api_base: "vectorsearch_api_base",
    api_key: "vectorsearch_openai_key",
    model: "vectorsearch_model"
  }.freeze

  attr_accessor(*SETTINGS.keys)

  validates :provider, inclusion: { in: PROVIDERS.keys }
  validates :api_base, length: { maximum: 2000 }
  validate :api_base_is_http, if: :custom?
  validates :api_key, presence: true
  validates :model, presence: true, unless: :openai?
  validates :model, length: { maximum: 255 }

  def self.current
    values = Setting.where(key: SETTINGS.values).to_h { |setting| [ setting.key, setting.value.presence ] }
    new(SETTINGS.transform_values { |key| values[key] })
  end

  # Model ids proposed in the settings, newest first
  def self.suggested_models(provider)
    return [] if provider == "openai_compatible"

    ids = RubyLLM.models.by_provider(provider).chat_models
      .select { |model| model.supports?(:function_calling) }
      .sort_by { |model| model.created_at.to_s }.reverse.map(&:id)
    provider == "openai" ? [ Vectorsearch::CHAT_MODEL ] | ids : ids
  end

  def initialize(attributes = {})
    super
    self.provider ||= "openai"
  end

  def openai?
    provider == "openai"
  end

  def custom?
    provider == "openai_compatible"
  end

  def configured?
    api_key.present?
  end

  # Saves the given attributes, all or none. A blank key keeps the current one
  # unless the service changes: a key must never reach a service other than the
  # one it was entered for.
  def update(attributes)
    attributes = attributes.to_h.symbolize_keys.transform_values { |value| value.to_s.strip.presence }
    new_key = attributes.delete(:api_key)
    previous_service = [ provider, api_base ]

    assign_attributes(attributes)
    self.api_base = custom? ? normalize_url(api_base) : nil
    self.api_key = new_key if new_key || previous_service != [ provider, api_base ]
    return false unless valid?

    Setting.transaction { SETTINGS.each { |attribute, key| Setting.set(key, public_send(attribute)) } }
    true
  end

  # New chat with the service, before any tuning. Assuming the model exists accepts
  # those newer than the RubyLLM registry, whose data is still used when there is any.
  def chat
    RubyLLM.chat(
      model: model || Vectorsearch::CHAT_MODEL, provider: slug.to_sym, protocol: PROVIDERS.dig(provider, :protocol),
      assume_model_exists: true, context: context
    )
  end

  private

  def slug
    PROVIDERS.fetch(provider).fetch(:slug, provider)
  end

  def context
    RubyLLM.context do |config|
      config.public_send("#{slug}_api_key=", api_key)
      config.public_send("#{slug}_api_base=", api_base) if custom?
    end
  end

  # The full endpoint is often pasted in place of the base URL
  def normalize_url(url)
    url&.sub(%r{/+\z}, "")&.delete_suffix("/chat/completions")&.sub(%r{/+\z}, "")
  end

  def api_base_is_http
    uri = URI.parse(api_base.to_s)
    errors.add(:api_base, :invalid_url) unless uri.is_a?(URI::HTTP) && uri.host.present?
  rescue URI::InvalidURIError
    errors.add(:api_base, :invalid_url)
  end
end
