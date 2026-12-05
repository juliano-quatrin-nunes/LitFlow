import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["source"]

  treatAsLyrics(event) {
    const lineNumber = Number(event.params.line) - 1
    const original = event.params.text
    const lines = this.sourceTarget.value.split("\n")
    if (lines[lineNumber] === `[${original.trim()}]`) {
      lines[lineNumber] = original
      this.sourceTarget.value = lines.join("\n")
      event.currentTarget.closest("[data-role=import-warning]").remove()
      this.sourceTarget.dispatchEvent(new Event("input", { bubbles: true }))
    }
  }
}
