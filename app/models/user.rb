class User < ApplicationRecord
  include Cachable

  # Columns the user can put next to the assigned tasks on the dashboard
  DASHBOARD_COLUMNS = {
    "tracks" => { title: "Ore ultimi 7 giorni" },
    "projects" => { title: "Progetti attivi" },
    "followed" => { title: "Task seguiti" },
    "unresolved" => { title: "Da rispondere" },
    "posts" => { title: "Bacheca", policy: "posts_index" },
    "crm" => { title: "CRM", policy: "crm" }
  }.freeze
  DASHBOARD_COLUMNS_DEFAULT = %w[tracks projects].freeze

  # RELATIONS
  ############################################################

  has_many :users_prefers, dependent: :destroy, class_name: "Users::Prefer"
  has_many :users_policies, dependent: :destroy, class_name: "Users::Policy"
  has_many :users_logs, dependent: :destroy, class_name: "Users::Log"

  has_many :projects_members, dependent: :destroy, class_name: "Projects::Member"
  has_many :projects_as_member, through: :projects_members, source: :project
  has_many :projects_logs, dependent: :destroy, class_name: "Projects::Log"

  has_many :tasks, dependent: :destroy
  has_many :tasks_tracks, dependent: :nullify, class_name: "Tasks::Track"
  has_many :tasks_followers, dependent: :nullify, class_name: "Tasks::Follower"
  has_many :tasks_comments, dependent: :nullify, class_name: "Tasks::Comment"

  has_many :posts, dependent: :nullify

  has_many :notifications, dependent: :destroy

  has_many :procedures_statuses_assignments, dependent: :nullify, class_name: "Procedures::Status", foreign_key: :assignment_user_id
  has_many :procedures_statuses_follows, dependent: :nullify, class_name: "Procedures::Status", foreign_key: :follow_user_id

  has_one_attached :image_profile

  # VALIDATIONS
  ############################################################

  validates :name, presence: true, length: { maximum: 50 }
  validates :surname, presence: true, length: { maximum: 50 }
  validates :email, presence: true, length: { maximum: 255 }, format: { with: /\A[\w+\-.]+@[a-z\d\-.]+\.[a-z]+\z/i }, uniqueness: { case_sensitive: false }
  validates :password, presence: true, length: { minimum: 6, maximum: 25 }, on: :create
  validate :image_profile_validation
  validate :dashboard_columns_validation, if: :dashboard_columns_changed?
  has_secure_password

  # A new password signs out every session opened with the old one: the session
  # cookie carries the version it was issued with (see ApplicationController#sign_in)
  before_save -> { self.session_version += 1 }, if: -> { persisted? && will_save_change_to_password_digest? }

  # Per-user API key: authenticates API requests as this user so data access
  # policies apply to the API too. Regenerate with #regenerate_api_key.
  has_secure_token :api_key, length: 36

  # TOTP second factor (Google Authenticator), mandatory for web sessions.
  # The secret is stored before the first code confirms it: otp_enabled_at
  # marks a completed setup. otp_last_step blocks replaying a used code.
  encrypts :otp_secret
  OTP_ISSUER = "Matilda"

  # HOOKS
  ############################################################

  before_validation do
    self.name = capitalize_first_char(name) if name.present?
    self.surname = surname.slice(0, 1).capitalize + surname.slice(1..-1) if surname.present?
    self.email = email.downcase if email.present?
  end

  # cache updates
  after_save_commit do
    User.cached_preview_data(id, true)
  end

  # QUESTIONS
  ############################################################

  def prefer?(resource_id, resource_type)
    cached_users_prefers[resource_type] && cached_users_prefers[resource_type].include?(resource_id)
  end

  def policy?(policy)
    cached_policies&.include?(policy)
  end

  # Sees the management menu and the tracked time of the other users
  def manages_users?
    %w[users_edit users_edit_policies users_edit_password users_destroy].any? { |policy| policy?(policy) }
  end

  def otp_enabled?
    otp_enabled_at.present?
  end

  # A web session needs the cookie version still current (see #session_version)
  # and a completed 2FA setup: sessions predating the setup are rejected
  # (unless 2FA is turned off, see config.x.require_otp).
  def valid_session?(cookie_session_version)
    (otp_enabled? || !Rails.configuration.x.require_otp) && session_version == cookie_session_version.to_i
  end

  # OTP
  ############################################################

  def otp_provisioning_uri
    ROTP::TOTP.new(otp_secret, issuer: OTP_ISSUER).provisioning_uri(email)
  end

  # Checks a code (one 30s step of drift allowed) and burns its time step, so
  # the same code can't be used twice. The first valid code completes setup.
  def verify_otp!(code)
    return false if otp_secret.blank?

    timestamp = ROTP::TOTP.new(otp_secret).verify(code.to_s.gsub(/\s/, ""), drift_behind: 30, after: otp_last_step.to_i * 30)
    return false unless timestamp

    update!(otp_last_step: timestamp / 30, otp_enabled_at: otp_enabled_at || Time.current)
  end

  # Admin reset (lost phone): a new setup is asked at the next login, and the
  # version bump signs out every open session.
  def reset_otp!
    update!(otp_secret: nil, otp_enabled_at: nil, otp_last_step: nil, session_version: session_version + 1)
  end

  def generate_otp_secret!
    update!(otp_secret: ROTP::Base32.random) if otp_secret.blank?
  end

  # HELPERS
  ############################################################

  # Never expose secrets through serialization (as_json/to_json), so API
  # responses and any include: [:user] can't leak digests or API keys.
  def serializable_hash(options = nil)
    super(options).except("password_digest", "api_key", "otp_secret", "otp_last_step", "dashboard_columns")
  end

  def available_dashboard_columns
    DASHBOARD_COLUMNS.select { |_key, column| column[:policy].nil? || policy?(column[:policy]) }
  end

  # The chosen ones, with the defaults in place of a column no longer allowed
  def visible_dashboard_columns
    ((dashboard_columns.to_a | DASHBOARD_COLUMNS_DEFAULT) & available_dashboard_columns.keys).first(DASHBOARD_COLUMNS_DEFAULT.size)
  end

  def complete_name
    [ surname, name ].join(" ")
  end

  def active_tasks_track
    @active_tasks_track ||= tasks_tracks.not_closed.order(start_at: :desc).first
  end

  def daily_tasks_tracks_time_spent
    @daily_tasks_tracks_time_spent ||= tasks_tracks.where(start_at: Time.now.beginning_of_day..Time.now.end_of_day).sum do |track|
      track.duration
    end
  end

  def image_profile_thumb
    image_profile.variant(resize: "100x100")
  end

  # Thumb url with placeholder fallback, safe to use in any view
  # Relative path, like Setting files: same origin for the CSP whatever host serves the page
  def image_profile_url
    return "/statics/placeholder-profile.jpg" unless image_profile.attached?

    Rails.application.routes.url_helpers.rails_representation_path(image_profile_thumb, only_path: true)
  end

  def policies
    @policies ||= users_policies.pluck(:policy).map(&:to_s)
  end

  def projects_as_member_ids
    @projects_as_member_ids ||= projects_members.pluck(:project_id)
  end

  def cached_users_logs_search_values(reset = false)
    Rails.cache.delete("User/cached_users_logs_search_values/#{id}") if reset

    @cached_users_logs_search_values ||= Rails.cache.fetch("User/cached_users_logs_search_values/#{id}", expires_in: 7.days) do
      users_logs.search.order(created_at: :desc).limit(99).pluck(:value).uniq.first(6)
    end
  end

  def cached_users_logs_credential_values(reset = false)
    Rails.cache.delete("User/cached_users_logs_credential_values/#{id}") if reset

    @cached_users_logs_credential_values ||= Rails.cache.fetch("User/cached_users_logs_credential_values/#{id}", expires_in: 7.days) do
      users_logs.credential.order(created_at: :desc).limit(99).pluck(:value).uniq.first(3)
    end
  end

  def cached_users_prefers(reset = false)
    Rails.cache.delete("User/cached_users_prefers/#{id}") if reset

    @cached_users_prefers ||= Rails.cache.fetch("User/cached_users_prefers/#{id}", expires_in: 7.days) do
      data = {}
      users_prefers.pluck(:resource_type).each do |resource_type|
        data[resource_type] = users_prefers.where(resource_type: resource_type).pluck(:resource_id)
      end
      data
    end
  end

  def cached_policies(reset = false)
    Rails.cache.delete("User/cached_policies/#{id}") if reset

    @cached_policies ||= Rails.cache.fetch("User/cached_policies/#{id}", expires_in: 7.days) do
      users_policies.pluck(:policy).map(&:to_s)
    end
  end

  # OPERATIONS
  ############################################################

  def update_policies(policies)
    ActiveRecord::Base.transaction do
      users_policies.destroy_all
      policies&.each do |policy|
        users_policies.create!(policy: policy)
      end
    end

    true
  rescue StandardError => e
    Rails.logger.error e
    errors.add(:base, e.message)
    false
  end

  def log_search(search)
    users_logs.create(typology: :search, value: search)
    cached_users_logs_search_values(true)
  end

  def log_credential(credential_id)
    users_logs.create(typology: :credential, value: credential_id)
    cached_users_logs_credential_values(true)
  end

  # CLASS
  ############################################################

  def self.cached_preview_data(user_id, reset = false)
    Rails.cache.delete("User/cached_preview_data/#{user_id}") if reset

    Rails.cache.fetch("User/cached_preview_data/#{user_id}", expires_in: 7.days) do
      user = User.find_by(id: user_id)

      image_profile_url = "/statics/placeholder-profile.jpg"
      if user&.image_profile&.attached?
        image_profile_url = Rails.application.routes.url_helpers.rails_representation_path(user.image_profile_thumb, only_path: true)
      end

      {
        image_profile_url: image_profile_url,
        # the user may have been deleted while references to it survive
        # (comments and tracks are nullified, denormalized ids are not)
        complete_name: user&.complete_name || "Utente rimosso"
      }
    end
  end

  private

  def dashboard_columns_validation
    columns = dashboard_columns.to_a & available_dashboard_columns.keys
    return if columns == dashboard_columns && columns.size == DASHBOARD_COLUMNS_DEFAULT.size

    errors.add(:base, "Scegli due colonne diverse")
  end

  def image_profile_validation
    return true unless image_profile.attached?
    return true if image_profile.content_type.in?(%w[image/jpeg image/png])

    errors.add(:image_profile, "needs to be a jpeg or png")
  end
end
