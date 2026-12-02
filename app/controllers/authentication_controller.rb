# frozen_string_literal: true

# AuthenticationController.
class AuthenticationController < ApplicationController
  before_action :limit_requests!, only: %i[login_action otp_action recover_password_action update_password_action first_run_action]
  before_action do
    @_flash_disabled = true
    @_navbar_disabled = true
    @_authentication = true
  end

  def login
    @user = User.new(user_login_params)
    @redirect = params[:redirect]
  end

  def login_action
    @user = User.find_by(user_login_params.except(:password))

    unless @user&.authenticate(user_login_params[:password])
      flash[:danger] = "Email o password non corretti"
      return redirect_to authentication_login_path(user_login_params.except(:password))
    end

    return complete_login(@user, params[:redirect]) unless Rails.configuration.x.require_otp

    start_otp_challenge(@user, params[:redirect])
    redirect_to authentication_otp_path
  end

  # Second login step: the authenticator code, preceded by the QR code setup
  # when the user has not configured 2FA yet
  def otp
    @user = otp_pending_user
    return redirect_to authentication_login_path unless @user
    return if @user.otp_enabled?

    @user.generate_otp_secret!
    @otp_qr_svg = RQRCode::QRCode.new(@user.otp_provisioning_uri).as_svg(module_size: 4, standalone: true, use_path: true, viewbox: true)
  end

  def otp_action
    @user = otp_pending_user
    return redirect_to authentication_login_path unless @user

    unless @user.verify_otp!(params[:code])
      flash[:danger] = "Codice non corretto"
      return redirect_to authentication_otp_path
    end

    redirect = cookies.encrypted[:otp_pending]["redirect"]
    cookies.delete(:otp_pending)
    complete_login(@user, redirect)
  end

  def recover_password; end

  # The reset page is addressed by an opaque token, never by the user id, and
  # unknown emails get the same answer: nobody can probe which accounts exist.
  def recover_password_action
    token = SecureRandom.urlsafe_base64(24)
    user = User.find_by(params.permit(:email))

    if user
      code = SecureRandom.hex(4).upcase
      Rails.cache.write(recover_password_cache_key(token), { user_id: user.id, code: code }, expires_in: 30.minutes)
      ApplicationMailer.recover_password_mail(user.email, code).deliver_now
    end

    flash[:success] = "Se l'email è registrata riceverai un codice per aggiornare la password"
    redirect_to authentication_update_password_path(token)
  end

  def update_password
    @token = params[:id]
  end

  def update_password_action
    @token = params[:id]
    recovery = Rails.cache.read(recover_password_cache_key(@token))
    @user = User.find_by(id: recovery[:user_id]) if recovery

    unless @user && ActiveSupport::SecurityUtils.secure_compare(recovery[:code], params[:code].to_s.upcase)
      flash[:danger] = "Codice non corretto"
      return redirect_to authentication_update_password_path(@token)
    end

    unless @user.update(params.permit(:password, :password_confirmation))
      flash[:danger] = @user.errors.full_messages.join(", ")
      return redirect_to authentication_update_password_path(@token)
    end

    # single use: the code dies with the first successful reset
    Rails.cache.delete(recover_password_cache_key(@token))
    flash[:success] = "Password aggiornata"
    redirect_to authentication_login_path
  end
  def logout
    sign_out
    redirect_to root_path
  end

  def first_run
    return redirect_to root_path if User.any?
    @user = User.new(user_first_run_params)
  end

  def first_run_action
    return redirect_to root_path if User.any?

    @user = User.new(user_first_run_params)

    unless @user.save
      flash[:danger] = @user.errors.full_messages.join(", ")
      return redirect_to authentication_first_run_path(user_first_run_params)
    end

    @user.update_policies(Users::Policy.policies.keys.reject { |key| key == "only_data_projects_as_member" })
    # 2FA applies to the first user too: the session starts after the setup
    Rails.configuration.x.require_otp ? start_otp_challenge(@user) : sign_in(@user)

    begin
      require "rake"
      Rails.application.load_tasks
      Rake::Task["create_default_data"].invoke
    rescue StandardError => e
      Rails.logger.error "Error while creating default data: #{e.message}"
      Rails.logger.error e.backtrace.join("\n")
    end

    redirect_to Rails.configuration.x.require_otp ? authentication_otp_path : root_path
  end

  private

  def complete_login(user, redirect)
    ApplicationMailer.login_success_mail(user.email, request.remote_ip).deliver_now
    sign_in(user)
    # url_from drops anything pointing to another host
    redirect_to url_from(redirect) || root_path
  end

  # Password verified, code still missing: a short-lived cookie remembers who
  # is logging in. The session version kills it if a reset happens meanwhile.
  def start_otp_challenge(user, redirect = nil)
    cookies.encrypted[:otp_pending] = {
      value: { "user_id" => user.id, "session_version" => user.session_version, "redirect" => redirect },
      expires: 10.minutes.from_now, httponly: true, secure: request.ssl?
    }
  end

  def otp_pending_user
    pending = cookies.encrypted[:otp_pending]
    User.find_by(id: pending["user_id"], session_version: pending["session_version"]) if pending.is_a?(Hash)
  end

  def recover_password_cache_key(token)
    "AuthenticationController/recover_password/#{token}"
  end

  def user_first_run_params
    params.permit(:name, :surname, :email, :password, :password_confirmation)
  end

  def user_login_params
    params.permit(:email, :password)
  end
end
