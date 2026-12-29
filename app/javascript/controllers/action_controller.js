import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { url: String }

  connect() {
    this.modalDOM = document.getElementById('actionModal')
    this.modal = bootstrap.Modal.getOrCreateInstance(this.modalDOM)

    if (this.detectActionInsideModalDOM()) {
      this.modal.show()
      this.focusFirstField()
      this.mirrorUrl()
    }
  }

  // Detail modals put their url in the page url (?modal=), so reloading or sharing
  // the link reopens them (see action-loader). replaceState keeps Turbo's history
  // entries untouched.
  // A non-addressable step (eg. the feedback after an action) drops the param.
  mirrorUrl() {
    const url = new URL(window.location)
    if (this.urlValue) {
      url.searchParams.set('modal', this.urlValue)
    } else if (url.searchParams.has('modal')) {
      url.searchParams.delete('modal')
    } else {
      return
    }

    window.history.replaceState(window.history.state, '', url)
  }

  // Sposta il focus sul primo campo del contenuto caricato in async nella modale.
  // Bootstrap intrappola e ripristina già il focus, ma non lo porta sul contenuto
  // del turbo frame quando arriva.
  focusFirstField() {
    const selector = 'input:not([type=hidden]):not([disabled]):not([data-skip-autofocus]), select:not([disabled]):not([data-skip-autofocus]), textarea:not([disabled]):not([data-skip-autofocus]), trix-editor:not([data-skip-autofocus])'
    // Only autofocus real form fields. No fallback to arbitrary links/buttons:
    // focusing a content link (e.g. the project tag) would fire its tooltip on focus.
    const target = this.modalDOM.querySelector(selector)
    if (!target) return

    if (this.modalDOM.classList.contains('show')) {
      target.focus()
    } else {
      this.modalDOM.addEventListener('shown.bs.modal', () => target.focus(), { once: true })
    }
  }

  closeModal(e) {
    this.modal.hide()
    // The hide was vetoed (unsaved changes, see action-loader): leave the frame
    // alone, and repeat the whole click only if the user discards them
    if (this.modal._isShown) {
      e?.preventDefault()
      const control = e?.currentTarget
      if (!control) return

      this.modalDOM.addEventListener('action:discard-answer', (answer) => {
        if (!answer.detail.discard) return

        answer.preventDefault()
        control.click()
      }, { once: true })
      return
    }

    if (e?.currentTarget?.getAttribute('data-turbo-frame') == '_top') {
      // hide.bs.modal already dropped ?modal= from the url (action-loader)
      Turbo.visit(window.location.href, { action: "replace" })
      e.preventDefault()
    } else {
      setTimeout(() => {
        const action = this.modalDOM.querySelector('#action')
        if (!action) return

        action.src = null
        action.innerHTML = ''
      }, 250)
    }
  }

  detectActionInsideModalDOM() {
    let result = false
    let counter = 0
    let parent = this.element.parentElement

    while (!result && counter < 10 && parent) {
      result = parent == this.modalDOM
      parent = parent.parentElement
      counter++
    }

    return result
  }
}
