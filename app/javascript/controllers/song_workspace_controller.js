import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["panel", "stepLink", "source", "failure", "group", "title", "key"]
  static values = { initial: Number, new: Boolean, keys: Array }

  connect() {
    this.step = this.initialValue
    this.slideSource = this.sourceTarget.value
    if (location.hash === "#cifra") {
      this.element.querySelector("#cifra")?.scrollIntoView({ block: "start" })
    }
  }

  navigate(event) {
    const step = event.params.step
    if (step === this.step) return
    if (step === 3 && !this.prepareChart()) return
    this.show(step)
    if (step === 3) this.updateSlideWarning()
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
    if (!this.prepareChart() || !this.detailsValid()) event.preventDefault()
  }

  prepareChart() {
    return this.element.querySelector("#cifra").dispatchEvent(new Event("chart:prepare", { cancelable: true }))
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

  show(step, focus = true) {
    this.step = step
    this.panelTargets.forEach(panel => { panel.hidden = Number(panel.dataset.step) !== step })
    this.stepLinkTargets.forEach(button => {
      if (Number(button.dataset.songWorkspaceStepParam) === step) button.setAttribute("aria-current", "true")
      else button.removeAttribute("aria-current")
    })
    if (focus) {
      this.panelTargets.find(panel => !panel.hidden)?.focus({ preventScroll: true })
      this.element.scrollIntoView({ block: "start" })
    }
  }
}
