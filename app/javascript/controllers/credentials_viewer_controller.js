import CredentialsUnlockController from 'libs/credentials_unlock_controller'
import { decrypt } from 'libs/crypter'

export default class extends CredentialsUnlockController {
  static targets = [
    'content',
    'input',
    'password',
    'passwordToggle',
    'copyNotice'
  ]

  reveal (cryptPassword) {
    this.inputTargets.forEach((target) => {
      target.value = decrypt(target.dataset.value, cryptPassword)
    })
    this.contentTarget.hidden = false
    this.copyPassword()
  }

  // Opening a credential is mostly about its password: copy it right away
  copyPassword () {
    const password = this.hasPasswordTarget ? this.passwordTarget.value : ''
    if (!password || !navigator.clipboard) return

    navigator.clipboard.writeText(password).then(() => {
      if (!this.hasCopyNoticeTarget) return

      this.copyNoticeTarget.textContent = 'Password copiata negli appunti.'
      clearTimeout(this.copyNoticeTimer)
      this.copyNoticeTimer = setTimeout(() => { this.copyNoticeTarget.textContent = '' }, 2500)
    }).catch(() => {})
  }

  disconnect () {
    clearTimeout(this.copyNoticeTimer)
  }

  togglePassword () {
    const visible = this.passwordTarget.type === 'password'
    this.passwordTarget.type = visible ? 'text' : 'password'
    this.passwordToggleTarget.setAttribute('aria-label', visible ? 'Nascondi password' : 'Mostra password')
    this.passwordToggleTarget.setAttribute('aria-pressed', visible)
    this.passwordToggleTarget.querySelector('i').className = visible ? 'bi bi-eye-slash' : 'bi bi-eye'
  }
}
