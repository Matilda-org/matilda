import { Controller } from '@hotwired/stimulus'

// Marks a title that does not fit on one line: on phones the CSS then shows it
// smaller on two lines, in the same height
export default class extends Controller {
  connect() {
    this.fit = this.fit.bind(this)
    window.addEventListener('resize', this.fit)
    this.fit()
    // The web font is wider or narrower than the fallback measured so far
    document.fonts?.ready.then(this.fit)
  }

  disconnect() {
    window.removeEventListener('resize', this.fit)
  }

  fit() {
    this.element.classList.remove('is-long')
    this.element.classList.toggle('is-long', this.element.scrollWidth > this.element.clientWidth)
  }
}
