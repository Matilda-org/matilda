/**
 * Styled replacement for window.confirm, used by every `data-turbo-confirm`.
 *
 * Native <dialog>: it opens in the top layer, so it also works above an open
 * Bootstrap modal or the assistant, and handles focus trap and Esc by itself.
 * Resolves to true only when the user confirms.
 */
export function confirmDialog({ message, confirmLabel = 'Conferma', cancelLabel = 'Annulla', danger = false }) {
  const dialog = document.createElement('dialog')
  dialog.className = 'c-confirm-dialog'
  dialog.setAttribute('aria-labelledby', 'confirm-dialog-message')
  dialog.innerHTML = `
    <form method="dialog" class="text-center">
      <h3 class="fs-5 mb-4" id="confirm-dialog-message"></h3>
      <div class="d-flex flex-wrap justify-content-center gap-2">
        <button value="cancel" class="btn btn-outline-secondary"></button>
        <button value="confirm" class="btn ${danger ? 'btn-danger' : 'btn-primary'}" autofocus></button>
      </div>
    </form>`
  dialog.querySelector('#confirm-dialog-message').textContent = message
  dialog.querySelector('[value=cancel]').textContent = cancelLabel
  dialog.querySelector('[value=confirm]').textContent = confirmLabel

  // Esc closes only this dialog, not the assistant listening on window
  dialog.addEventListener('keydown', (event) => event.stopPropagation())

  document.body.append(dialog)
  dialog.showModal()

  return new Promise((resolve) => {
    dialog.addEventListener('close', () => {
      dialog.remove()
      resolve(dialog.returnValue === 'confirm')
    }, { once: true })
  })
}

// data-turbo-confirm holds the JSON of the turbo_confirm helper, or a plain question
export function turboConfirm(value) {
  return confirmDialog(value.startsWith('{') ? JSON.parse(value) : { message: value })
}
