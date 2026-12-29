/**
 * Styled replacement for window.confirm, used by every `data-turbo-confirm`.
 *
 * Native <dialog>: it opens in the top layer, so it also works above an open
 * Bootstrap modal or the assistant, and handles focus trap and Esc by itself.
 * Resolves to true only when the user confirms.
 */
export function confirmDialog(message) {
  const dialog = document.createElement('dialog')
  dialog.className = 'c-confirm-dialog'
  dialog.setAttribute('aria-labelledby', 'confirm-dialog-message')
  dialog.innerHTML = `
    <form method="dialog" class="text-center">
      <h3 class="fs-5 mb-4" id="confirm-dialog-message"></h3>
      <div class="d-flex justify-content-center gap-3">
        <button value="cancel" class="btn btn-outline-secondary">Annulla</button>
        <button value="confirm" class="btn btn-primary" autofocus>Conferma</button>
      </div>
    </form>`
  dialog.querySelector('#confirm-dialog-message').textContent = message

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
