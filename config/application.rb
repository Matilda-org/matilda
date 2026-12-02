require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Matilda
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 7.0

    # TOTP 2FA is mandatory for web sessions; development turns it off (see development.rb)
    config.x.require_otp = true

    # Set supported languages.
    config.i18n.available_locales = [ :it, :en ]
    config.i18n.default_locale = :it
    I18n.backend.class.send(:include, I18n::Backend::Cascade)

    # Set default storage vairants manager.
    config.active_storage.variant_processor = :mini_magick
    config.active_storage.track_variants = true

    # Load libs
    config.autoload_paths << Rails.root.join("lib")

    # Private app: keep every response (HTML, JSON, files, redirects) out of search engines.
    config.action_dispatch.default_headers["X-Robots-Tag"] = "noindex, nofollow, noarchive"

    # Setup active record encryption
    config.active_record.encryption.primary_key = ENV["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"] || Rails.application.credentials.dig(:active_record_encryption, :primary_key)
    config.active_record.encryption.deterministic_key = ENV["ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY"] || Rails.application.credentials.dig(:active_record_encryption, :deterministic_key)
    config.active_record.encryption.key_derivation_salt = ENV["ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT"] || Rails.application.credentials.dig(:active_record_encryption, :key_derivation_salt)

    if [ config.active_record.encryption.primary_key, config.active_record.encryption.deterministic_key, config.active_record.encryption.key_derivation_salt ].any?(&:blank?)
      raise "Active Record encryption keys must be configured with ENV variables or Rails credentials"
    end
  end
end
