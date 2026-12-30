import { Controller } from '@hotwired/stimulus'

// Theme choice (light, dark, auto), kept in this browser. The layout applies it
// before the page is drawn (window.applyTheme).
export default class extends Controller {
  static targets = ['option']

  connect () {
    this.show()
  }

  choose ({ params: { name } }) {
    localStorage.setItem('theme', name)
    window.applyTheme()
    this.show()
  }

  show () {
    const theme = localStorage.getItem('theme') || 'light'
    this.optionTargets.forEach((option) => {
      const chosen = option.dataset.themeNameParam === theme
      option.classList.toggle('active', chosen)
      option.setAttribute('aria-pressed', chosen)
    })
  }
}
