import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["panel", "stepLink", "paste", "source", "preview", "warnings", "failure", "group", "save", "title", "key"]
  static values = { initial: Number, new: Boolean, preview: String, keys: Array }

  connect() {
    this.step = this.initialValue
    this.convertedPaste = this.newValue && this.step === 1 ? null : this.pasteTarget.value
    this.convertedSource = this.previewedSource = this.sourceTarget.value
    this.slideSource = this.sourceTarget.value
    this.navigation = 0
    this.show(this.step, this.step > 1)
  }

  disconnect() {
    clearTimeout(this.refreshTimer)
    this.request?.abort()
  }

  navigate(event) { this.go(event.params.step) }
  details() { this.go(1) }
  returnToReview() { this.go(2) }
  review() { this.go(2) }

  async go(number) {
    const navigation = ++this.navigation
    if (number === this.step) return
    if (number === 1) return this.show(1)
    if (!this.detailsValid()) return
    if (this.convertedPaste !== this.pasteTarget.value) {
      if (this.sourceTarget.value !== this.convertedSource &&
          !window.confirm("Substituir a cifra revisada pela nova conversão?")) return
      if (!await this.fetchPreview(true) || navigation !== this.navigation) return
    }

    if (number === 3 && this.newValue) {
      this.show(2, false)
      this.element.requestSubmit(this.saveTarget)
      return
    }

    this.show(number)
    if (number === 2 && this.previewedSource !== this.sourceTarget.value) this.refresh()
    if (number === 3) this.updateSlideWarning()
  }

  scheduleRefresh() {
    const lines = this.sourceTarget.value.split("\n")
    this.warningsTarget.querySelectorAll("button[data-chordpro-review-line-param]").forEach(button => {
      const line = Number(button.dataset.chordproReviewLineParam) - 1
      button.closest("[data-role=import-warning]").hidden =
        lines[line] !== "[" + button.dataset.chordproReviewTextParam.trim() + "]"
    })
    clearTimeout(this.refreshTimer)
    this.refreshTimer = setTimeout(() => this.refresh(), 220)
  }

  refresh() {
    clearTimeout(this.refreshTimer)
    if (this.step === 2) return this.fetchPreview(false)
  }

  async fetchPreview(convert) {
    clearTimeout(this.refreshTimer)
    this.request?.abort()
    const request = new AbortController()
    this.request = request
    const pasted = this.pasteTarget.value
    const source = this.sourceTarget.value
    const payload = { repertoire_music: { content_raw: source } }
    if (convert) payload.pasted_chart = pasted
    this.failureTarget.hidden = true
    this.previewTarget.setAttribute("aria-busy", "true")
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
      this.previewedSource = result.source
      this.previewTarget.innerHTML = result.preview
      return true
    } catch (error) {
      if (!request.signal.aborted) {
        this.failureTarget.textContent = "Não foi possível atualizar a prévia. Tente novamente. Sua cifra continua no formulário."
        this.failureTarget.hidden = false
      }
      return false
    } finally {
      if (this.request === request) this.previewTarget.removeAttribute("aria-busy")
    }
  }

  regenerated(event) { this.slideSource = event.detail.source }

  updateSlideWarning() {
    const banner = this.element.querySelector("[data-role=cifra-changed-banner]")
    if (banner) banner.hidden = banner.dataset.stale !== "true" && this.sourceTarget.value === this.slideSource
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
    if (this.step === 1) {
      event.preventDefault()
      this.review()
    } else if (!this.detailsValid()) {
      event.preventDefault()
    }
  }

  detailsValid() {
    this.titleTarget.setCustomValidity(this.titleTarget.value.trim() ? "" : "Informe o título da música.")
    this.keyTarget.setCustomValidity(this.keysValue.includes(this.keyTarget.value.trim()) ? "" : "Informe um tom válido, como D, G ou Am.")

    let firstMissingGroup
    if (this.newValue) {
      for (const group of this.groupTargets) {
        const missing = !group.querySelector("input:checked")
        group.querySelector("[role=alert]").hidden = !missing
        group.setAttribute("aria-invalid", String(missing))
        if (missing) firstMissingGroup ||= group.querySelector("input[type=checkbox]")
      }
    }
    if (this.element.checkValidity() && !firstMissingGroup) return true
    this.show(1, false)
    if (this.element.reportValidity()) firstMissingGroup?.focus()
    return false
  }

  show(number, focus = true) {
    this.step = number
    this.panelTargets.forEach((panel, index) => { panel.hidden = index + 1 !== number })
    this.stepLinkTargets.forEach((item, index) => {
      if (index + 1 === number) item.setAttribute("aria-current", "step")
      else item.removeAttribute("aria-current")
    })
    if (focus) this.panelTargets[number - 1]?.focus({ preventScroll: true })
    if (focus) this.element.scrollIntoView({ block: "start" })
  }
}
