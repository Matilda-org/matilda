import { Controller } from '@hotwired/stimulus'
import { storedCryptPassword, unlockCryptPassword } from 'libs/crypt_password'

// Base of the controllers using the unlock panel (credentials/shared/_unlock):
// asks the encryption password when it is not stored yet, then hands it to the
// subclass through `reveal(cryptPassword)`.
export default class extends Controller {
  static targets = ['unlock', 'unlockPassword', 'unlockError']

  static values = {
    phrase: { type: String, default: '' }
  }

  connect () {
    const cryptPassword = storedCryptPassword(this.phraseValue)
    if (cryptPassword) {
      this.reveal(cryptPassword)
    } else {
      this.unlockTarget.hidden = false
      this.unlockPasswordTarget.focus()
    }
  }

  // Click on the button or a key in the field: checked by hand, as key filters
  // (keydown.enter) need Stimulus 3.2
  unlock (e) {
    if (e.type === 'keydown' && e.key !== 'Enter') return

    e.preventDefault()

    const cryptPassword = unlockCryptPassword(this.phraseValue, this.unlockPasswordTarget.value)
    if (!cryptPassword) {
      this.unlockErrorTarget.textContent = 'Password non valida, riprova.'
      this.unlockPasswordTarget.setAttribute('aria-invalid', 'true')
      this.unlockPasswordTarget.select()
      return
    }

    this.unlockTarget.hidden = true
    this.unlockPasswordTarget.value = ''
    this.reveal(cryptPassword)
  }
}
