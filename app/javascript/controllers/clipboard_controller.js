import { Controller } from '@hotwired/stimulus'

const SUCCESS_MS = 2000

// Copies the source field and shows the success content (HTML) on the button for a moment
export default class extends Controller {
  static targets = ['button', 'source']

  connect () {
    if (this.hasButtonTarget) this.originalHTML = this.buttonTarget.innerHTML
  }

  async copy (event) {
    event.preventDefault()
    await navigator.clipboard.writeText(this.sourceTarget.value)
    this.copied()
  }

  copied () {
    if (!this.hasButtonTarget) return

    clearTimeout(this.timeout)
    this.buttonTarget.innerHTML = this.data.get('successContent')
    this.timeout = setTimeout(() => {
      this.buttonTarget.innerHTML = this.originalHTML
    }, SUCCESS_MS)
  }
}
