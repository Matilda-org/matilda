require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "should be valid with valid attributes" do
    user = User.new(
      name: "Giulia",
      surname: "Bianchi",
      email: "giulia.bianchi+1@example.com",
      password: "password456",
      password_confirmation: "password456"
    )
    assert user.valid?
    assert user.save
  end

  test "name should be present" do
    user = User.new(
      name: "",
      surname: "Rossi",
      email: "test+name@example.com",
      password: "password123",
      password_confirmation: "password123"
    )
    assert_not user.valid?
  end

  test "surname should be present" do
    user = User.new(
      name: "Mario",
      surname: "",
      email: "test+surname@example.com",
      password: "password123",
      password_confirmation: "password123"
    )
    assert_not user.valid?
  end

  test "email should be present" do
    user = User.new(
      name: "Mario",
      surname: "Rossi",
      email: "",
      password: "password123",
      password_confirmation: "password123"
    )
    assert_not user.valid?
  end

  test "email should be valid format" do
    user = User.new(
      name: "Mario",
      surname: "Rossi",
      email: "invalid_email",
      password: "password123",
      password_confirmation: "password123"
    )
    assert_not user.valid?
  end

  test "email should be unique" do
    user1 = User.create!(
      name: "Mario",
      surname: "Rossi",
      email: "unique@example.com",
      password: "password123",
      password_confirmation: "password123"
    )
    user2 = User.new(
      name: "Luigi",
      surname: "Bianchi",
      email: "UNIQUE@EXAMPLE.COM",
      password: "password456",
      password_confirmation: "password456"
    )
    assert_not user2.valid?
  end

  test "password should be present on create" do
    user = User.new(
      name: "Mario",
      surname: "Rossi",
      email: "test+password@example.com",
      password: "",
      password_confirmation: ""
    )
    assert_not user.valid?
  end

  test "password should have minimum length" do
    user = User.new(
      name: "Mario",
      surname: "Rossi",
      email: "test+minlength@example.com",
      password: "123",
      password_confirmation: "123"
    )
    assert_not user.valid?
  end

  test "complete_name returns correct format" do
    user = User.new(
      name: "Mario",
      surname: "Rossi",
      email: "test+completename@example.com",
      password: "password123",
      password_confirmation: "password123"
    )
    assert_equal "Rossi Mario", user.complete_name
  end

  test "email should be downcased before save" do
    user = User.create!(
      name: "Luca",
      surname: "Verdi",
      email: "LUCA.VERDI+downcase@EXAMPLE.COM",
      password: "password789",
      password_confirmation: "password789"
    )
    assert_equal user.email.downcase, user.reload.email
  end

  test "serialization never exposes the password digest" do
    user = users(:one)

    assert_not_includes user.as_json.keys, "password_digest"
    assert_not_includes user.serializable_hash.keys, "password_digest"
  end

  test "verify_otp! completes setup and rejects a replayed code" do
    user = users(:one)
    user.update!(otp_enabled_at: nil)
    user.generate_otp_secret!
    code = ROTP::TOTP.new(user.otp_secret).now

    assert_not user.verify_otp!("000000") if code != "000000"
    assert user.verify_otp!(code)
    assert user.otp_enabled?
    assert_not user.verify_otp!(code)
    assert_not_includes user.as_json.keys, "otp_secret"
  end

  test "valid_session? requires a completed 2FA setup" do
    user = users(:one)
    assert user.valid_session?(user.session_version)

    user.reset_otp!
    assert_not user.valid_session?(user.session_version)
  end

  test "valid_session? skips the 2FA setup when 2FA is turned off" do
    user = users(:one)
    user.update!(otp_enabled_at: nil)
    Rails.configuration.x.require_otp = false
    assert user.valid_session?(user.session_version)
    assert_not user.valid_session?(user.session_version + 1)
  ensure
    Rails.configuration.x.require_otp = true
  end
end
