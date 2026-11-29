import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  choose({ target }) {
    if (!target.checked) return
    for (const option of this.element.querySelectorAll("input[type=checkbox]")) {
      if (option !== target && (target.dataset.slug === "geral" || option.dataset.slug === "geral")) option.checked = false
    }
  }
}
