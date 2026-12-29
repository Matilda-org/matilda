import CredentialsUnlockController from 'libs/credentials_unlock_controller'
import { crypt, decrypt } from 'libs/crypter'

export default class extends CredentialsUnlockController {
  static targets = [
    'fields',
    'submit',
    'secureUsername',
    'securePassword',
    'secureContent',
    'username',
    'password',
    'content'
  ]

  reveal (cryptPassword) {
    this.cryptPassword = cryptPassword
    this.usernameTarget.value = decrypt(this.secureUsernameTarget.value, cryptPassword)
    this.passwordTarget.value = decrypt(this.securePasswordTarget.value, cryptPassword)
    this.contentTarget.value = decrypt(this.secureContentTarget.value, cryptPassword)
    this.fieldsTarget.hidden = false
    this.submitTarget.disabled = false
  }

  onSubmit (e) {
    // never send plain values, nor values encrypted without the password
    if (!this.cryptPassword) {
      e.preventDefault()
      return
    }

    this.secureUsernameTarget.value = crypt(this.usernameTarget.value, this.cryptPassword)
    this.securePasswordTarget.value = crypt(this.passwordTarget.value, this.cryptPassword)
    this.secureContentTarget.value = crypt(this.contentTarget.value, this.cryptPassword)

    this.usernameTarget.setAttribute('disabled', true)
    this.passwordTarget.setAttribute('disabled', true)
    this.contentTarget.setAttribute('disabled', true)
  }
}
