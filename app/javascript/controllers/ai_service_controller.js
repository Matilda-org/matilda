import { Controller } from '@hotwired/stimulus'

// AI service form: the URL field and the suggested models follow the chosen provider
export default class extends Controller {
  static targets = ['provider', 'apiBase', 'model']
  static values = { defaultModel: String }

  connect () {
    this.refresh()
  }

  // The model of a provider means nothing to another one
  changeProvider () {
    this.modelTarget.value = ''
    this.refresh()
  }

  refresh () {
    const provider = this.providerTarget.value
    const custom = provider === 'openai_compatible'
    const openai = provider === 'openai'

    this.apiBaseTarget.hidden = !custom
    this.apiBaseTarget.querySelector('input').required = custom

    this.modelTarget.setAttribute('list', `ai-models-${provider}`)
    this.modelTarget.required = !openai
    this.modelTarget.labels[0].classList.toggle('required', !openai)
    this.modelTarget.placeholder = openai ? `Predefinito: ${this.defaultModelValue}` : 'ID del modello'
  }
}
