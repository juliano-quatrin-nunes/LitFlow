import { Controller } from "@hotwired/stimulus"
import Sortable from "sortablejs"

export default class extends Controller {
  static targets = ["sections", "sequence", "strip", "chip", "label", "type", "lines", "preview", "mergeButton"]

  connect() {
    this.sections = JSON.parse(this.sectionsTarget.value)
    this.order = JSON.parse(this.sequenceTarget.value)
    this.selected = 0
    this.render()
    this.sortable = Sortable.create(this.stripTarget, {
      handle: ".handle", animation: 150,
      onEnd: ({ oldIndex, newIndex }) => this.move(oldIndex, newIndex)
    })
  }

  disconnect() { this.sortable?.destroy() }

  index(event) { return Number(event.currentTarget.parentElement.dataset.index) }

  select(event) {
    this.selected = this.index(event)
    this.render(true)
  }

  duplicate(event) {
    const index = this.index(event)
    this.order.splice(index + 1, 0, this.order[index])
    this.changed(index + 1)
  }

  remove(event) {
    const index = this.index(event)
    if (this.order.indexOf(this.order[index]) === index) return
    this.order.splice(index, 1)
    this.changed(Math.min(index, this.order.length - 1))
  }

  left(event) {
    const index = this.index(event)
    this.move(index, index - 1)
  }

  right(event) {
    const index = this.index(event)
    this.move(index, index + 1)
  }

  merge() {
    const index = this.selected
    if (index + 1 >= this.order.length) return

    const first = this.section
    const next = this.sections.find(section => section.id === this.order[index + 1])
    this.order.splice(index, 2)
    // Repetitions outside this pair keep their original lyrics.
    const id = this.order.includes(first.id) ? crypto.randomUUID() : first.id
    const merged = { ...first, id, lines: [...first.lines, ...next.lines] }
    this.sections = this.sections.filter(section =>
      section.id !== id && (section.id !== next.id || this.order.includes(next.id))
    )
    this.sections.push(merged)
    this.order.splice(index, 0, id)
    this.sectionsTarget.value = JSON.stringify(this.sections)
    this.sectionsTarget.disabled = false
    this.changed(index)
  }

  move(from, to) {
    if (to < 0 || to >= this.order.length || from === to) return
    this.order.splice(to, 0, this.order.splice(from, 1)[0])
    this.changed(to)
  }

  changed(index) {
    this.selected = index
    this.sequenceTarget.value = JSON.stringify(this.order)
    this.sequenceTarget.disabled = false
    this.render(true)
  }

  get section() { return this.sections.find(section => section.id === this.order[this.selected]) }

  edit() {
    Object.assign(this.section, { label: this.labelTarget.value, type: this.typeTarget.value, lines: this.linesTarget.value.split("\n") })
    this.sectionsTarget.value = JSON.stringify(this.sections)
    this.sectionsTarget.disabled = false
    this.previewTarget.textContent = this.linesTarget.value
    this.renderStrip()
  }

  render(focus = false) {
    this.mergeButtonTarget.disabled = this.selected + 1 >= this.order.length
    this.renderStrip()
    if (!this.section) return
    this.labelTarget.value = this.section.label
    this.typeTarget.value = this.section.type
    this.linesTarget.value = this.section.lines.join("\n")
    this.previewTarget.textContent = this.linesTarget.value
    if (focus) this.stripTarget.children[this.selected].querySelector("button").focus()
  }

  renderStrip() {
    const chips = this.order.map((id, index) => {
      const section = this.sections.find(section => section.id === id)
      const label = section?.label || id
      const chip = this.chipTarget.content.firstElementChild.cloneNode(true)
      chip.dataset.index = index
      const [select, duplicate, remove] = chip.querySelectorAll("button")
      select.textContent = label
      select.setAttribute("aria-pressed", String(index === this.selected))
      duplicate.setAttribute("aria-label", "Duplicar " + label)
      remove.setAttribute("aria-label", "Remover repetição de " + label)
      remove.hidden = this.order.indexOf(id) === index
      return chip
    })
    this.stripTarget.replaceChildren(...chips)
  }
}
