import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["input", "form", "frame", "filters", "pending"]

  connect() {
    // Turbo history snapshots can contain the draft typed before a frame visit.
    this.lastQuery = this.filtersTarget.dataset.query
    this.inputTarget.value = this.lastQuery
    this.cancel()
  }

  disconnect() {
    this.cancel()
  }

  cancel() {
    clearTimeout(this.timer)
    this.timer = null
    if (this.hasPendingTarget) this.pendingTarget.hidden = true
  }

  edit() {
    this.cancel()
    if (this.composing || this.inputTarget.value === this.lastQuery) return
    this.pendingTarget.hidden = false
    this.timer = setTimeout(() => this.flush(), 3000)
  }

  enter(event) {
    if (this.composing || event.isComposing || event.keyCode === 229) return
    event.preventDefault()
    this.flush()
  }

  flush() {
    if (!this.composing && this.timer !== null) this.formTarget.requestSubmit()
  }

  submitted(event) {
    if (this.composing) {
      event.preventDefault()
      return
    }
    this.cancel()
    this.lastQuery = this.inputTarget.value
  }

  startComposition() {
    this.composing = true
    this.cancel()
  }

  endComposition() {
    this.composing = false
    this.edit()
  }

  keepFilterClick(event) {
    // A blur submission can replace the button between pointerdown and click.
    if (this.timer !== null && event.target.closest("a, button")) event.preventDefault()
  }

  filter(event) {
    const link = event.currentTarget
    const url = new URL(link.href)
    const query = this.inputTarget.value
    if (query) url.searchParams.set("q", query)
    else url.searchParams.delete("q")
    link.href = url.href
    this.lastQuery = query
    this.cancel()
  }

  clear(event) {
    this.inputTarget.value = ""
    this.filter(event)
  }

  trackRequest(event) {
    if (event.target === this.formTarget || event.target === this.frameTarget) {
      this.latestURL = event.detail.url.href
    }
  }

  checkResponse(event) {
    if (event.target !== this.formTarget && event.target !== this.frameTarget) return
    const response = event.detail.fetchResponse.response
    if (!response.redirected && response.url !== this.latestURL) event.preventDefault()
  }
}
