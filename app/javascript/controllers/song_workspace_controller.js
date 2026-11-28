import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["panel", "paste", "source", "preview", "warnings", "failure", "group"]
  static values = { initial: Number, new: Boolean, preview: String }

  connect() {
    this.step = this.initialValue
    this.convertedPaste = this.newValue && this.step === 1 ? null : this.pasteTarget.value
    this.convertedSource = this.sourceTarget.value
    this.show(this.step, this.step > 1)
  }

  disconnect() {
    this.request?.abort()
  }

  details() { this.show(1) }
  returnToReview() { this.show(2) }

  async review() {
    if (!this.detailsValid()) return
    if (this.convertedPaste !== this.pasteTarget.value) {
      if (this.sourceTarget.value !== this.convertedSource &&
          !window.confirm("Substituir a cifra revisada pela nova conversão?")) return
      if (!await this.fetchPreview(true)) return
    }
    this.show(2)
  }

  refresh() { return this.fetchPreview(false) }

  async fetchPreview(convert) {
    this.request?.abort()
    const request = new AbortController()
    this.request = request
    const pasted = this.pasteTarget.value
    const source = this.sourceTarget.value
    const payload = { repertoire_music: { content_raw: source } }
    if (convert) payload.pasted_chart = pasted
    this.failureTarget.hidden = true
    try {
      const response = await fetch(this.previewValue, {
        method: "POST", signal: request.signal,
        headers: {
          "Content-Type": "application/json", Accept: "application/json",
          "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content || ""
        },
        body: JSON.stringify(payload)
      })
      if (!response.ok) throw new Error()
      const result = await response.json()
      if (request.signal.aborted || pasted !== this.pasteTarget.value || source !== this.sourceTarget.value) return false
      if (convert) {
        this.sourceTarget.value = result.source
        this.convertedPaste = pasted
        this.convertedSource = result.source
        this.warningsTarget.innerHTML = result.warnings
      }
      this.previewTarget.innerHTML = result.preview
      return true
    } catch (error) {
      if (!request.signal.aborted) {
        this.failureTarget.textContent = "Não foi possível atualizar a prévia. Tente novamente. Sua cifra continua no formulário."
        this.failureTarget.hidden = false
      }
      return false
    }
  }

  checkResponse(event) {
    if (event.detail.fetchResponse.statusCode >= 500) this.saveFailed(event)
  }

  saveFailed(event) {
    event.preventDefault()
    this.failureTarget.textContent = "O envio falhou. Seu rascunho continua aqui para tentar novamente."
    this.failureTarget.hidden = false
  }

  submit(event) {
    if (this.step !== 1) return
    event.preventDefault()
    this.review()
  }

  detailsValid() {
    let firstInvalid
    if (this.newValue) {
      for (const group of this.groupTargets) {
        const missing = !group.querySelector("input:checked")
        group.querySelector("[role=alert]").hidden = !missing
        group.setAttribute("aria-invalid", String(missing))
        if (missing) firstInvalid ||= group.querySelector("input[type=checkbox]")
      }
    }
    if (!this.element.reportValidity()) return false
    firstInvalid?.focus()
    return !firstInvalid
  }

  show(number, focus = true) {
    this.step = number
    this.panelTargets.forEach((panel, index) => { panel.hidden = index + 1 !== number })
    this.element.querySelectorAll(".stepper__item").forEach((item, index) => {
      const step = index + 1
      for (const status of ["current", "pending", "completed"]) item.classList.remove("stepper__item-" + status)
      item.classList.add("stepper__item-" + (step === number ? "current" : step < number ? "completed" : "pending"))
      if (step === number) item.setAttribute("aria-current", "step")
      else item.removeAttribute("aria-current")
    })
    if (focus) this.panelTargets[number - 1]?.focus()
  }
}
