require "application_system_test_case"

class CredentialsTest < ApplicationSystemTestCase
  test "secrets are encrypted in the browser and unlocked with the password" do
    sign_in "credentials_index", "credentials_set_phrase", "credentials_create"
    visit credentials_path

    fill_in "Password", with: "team-secret", exact: true
    fill_in "Conferma password", with: "team-secret"
    click_button "Conferma"
    assert_text "Password di criptazione impostata"

    visit credentials_path
    click_link "Salva nuova credenziale"
    unlock_with "team-secret"
    fill_in "Nome", with: "Staging server"
    fill_in "Username", with: "deploy"
    fill_in "Password", with: "s3cret", exact: true
    click_button "Conferma"
    assert_text "Staging server"

    credential = Credential.find_by!(name: "Staging server")
    assert_not_includes [ credential.secure_username, credential.secure_password ], "s3cret"
    assert_predicate credential.secure_password, :present?

    # Another browser: the password is not stored yet
    page.execute_script("localStorage.clear()")
    visit credentials_path(search: "Staging")
    click_link "Visualizza"
    unlock_with "wrong"
    assert_text "Password non valida, riprova."
    assert_no_field "Username"

    unlock_with "team-secret"
    assert_field "Username", with: "deploy", readonly: true
    assert_field "Password", with: "s3cret", readonly: true, exact: true
  end

  private

  def unlock_with(password)
    fill_in "Password di criptazione", with: password
    press :enter
  end
end
