import { Controller } from "@hotwired/stimulus"
import Sortable from "sortablejs"

export default class extends Controller {
  static targets = [
    "sections", "sequence", "strip", "thumbnail", "suggestion", "pairTitle", "accept", "previewToggle",
    "error", "undoRow", "heading", "moveBack", "moveForward", "removeButton", "mergeButton",
    "preview", "pageControls", "pageLabel", "previousPage", "nextPage", "bold", "color", "size", "formatHint"
  ]

  static values = { layout: Object, theme: Object, url: String }

  connect() {
    this.sections = JSON.parse(this.sectionsTarget.value)
    const sectionIds = new Set(this.sections.map(section => section.id))
    this.order = JSON.parse(this.sequenceTarget.value).filter(id => sectionIds.has(id))
    this.occurrences = this.order.map((_, index) => index)
    this.nextOccurrence = this.occurrences.length
    this.dismissed = new Set()
    this.layout = this.layoutValue
    this.selected = this.page = this.block = 0
    this.renderStrip()
    this.render()
    this.sortable = Sortable.create(this.stripTarget, {
      handle: ".slide-drag-handle",
      animation: matchMedia("(prefers-reduced-motion: reduce)").matches ? 0 : 150,
      onEnd: ({ oldIndex, newIndex }) => this.move(oldIndex, newIndex)
    })
  }

  disconnect() {
    this.sortable?.destroy()
    this.request?.abort()
    clearTimeout(this.refreshTimer)
  }

  get section() { return this.sections.find(section => section.id === this.order[this.selected]) }
  get blocks() { return this.section?.blocks || (this.section ? [this.section] : []) }
  get pages() { return this.layout.pages[this.order[this.selected]] || [] }
  get comparing() { return this.pointerComparison || this.focusComparison || this.touchComparison }

  select(event) { this.selectIndex(Number(event.currentTarget.dataset.index), true) }

  navigate(event) {
    const key = event.key
    const index = key === "Home" ? 0 : key === "End" ? this.order.length - 1 : this.selected + (key === "ArrowLeft" ? -1 : 1)
    this.selectIndex(index, true)
  }

  selectIndex(index, focus = false) {
    if (index < 0 || index >= this.order.length) return
    if (this.selected !== index) {
      this.finishTextEdit()
      this.selected = index
      this.page = this.block = 0
    }
    this.resetComparison()
    this.render()
    if (focus) this.focusSelection()
  }

  focusSelection() {
    const button = this.stripTarget.children[this.selected]?.querySelector("button")
    button?.focus({ preventScroll: true })
    button?.scrollIntoView({ block: "nearest", inline: "nearest" })
  }

  duplicate() {
    this.occurrences.splice(this.selected + 1, 0, this.nextOccurrence++)
    this.order.splice(this.selected + 1, 0, this.order[this.selected])
    this.changed(this.selected + 1)
  }

  remove() {
    if (this.order.indexOf(this.order[this.selected]) === this.selected) return
    this.occurrences.splice(this.selected, 1)
    this.order.splice(this.selected, 1)
    this.changed(this.selected - 1)
  }

  moveSelected(event) { this.move(this.selected, this.selected + event.params.offset) }

  move(from, to) {
    if (to < 0 || to >= this.order.length || from === to) return
    this.occurrences.splice(to, 0, this.occurrences.splice(from, 1)[0])
    this.order.splice(to, 0, this.order.splice(from, 1)[0])
    this.changed(to)
  }

  changed(index, { keepUndo = false } = {}) {
    if (!keepUndo) this.undoState = null
    this.sequenceTarget.value = JSON.stringify(this.order)
    this.sequenceTarget.disabled = false
    this.scheduleRefresh(0)
    this.renderStrip()
    this.selectIndex(index, true)
  }

  pairKey(index) { return this.occurrences.slice(index, index + 2).join("/") }

  get pair() {
    for (const index of [this.selected, this.selected - 1]) {
      if (index < 0 || this.dismissed.has(this.pairKey(index))) continue
      const pair = this.layout.pairs.find(({ ids }) => this.order[index] === ids[0] && this.order[index + 1] === ids[1])
      if (pair) return { ...pair, index }
    }
  }

  compareWithPointer(event) {
    if (event.pointerType === "mouse" || event.pointerType === "pen") {
      this.pointerComparison = true
      this.renderPreview()
    }
  }

  stopPointerComparison() {
    this.pointerComparison = false
    this.renderPreview()
  }

  compareWithFocus(event) {
    if (event.currentTarget.matches(":focus-visible")) {
      this.focusComparison = true
      this.renderPreview()
    }
  }

  stopFocusComparison() {
    this.focusComparison = false
    this.renderPreview()
  }

  toggleComparison() {
    this.touchComparison = !this.touchComparison
    this.renderPreview()
    this.suggestionTarget.scrollIntoView({ block: "start" })
  }

  resetComparison() { this.pointerComparison = this.focusComparison = this.touchComparison = false }

  clearComparison() {
    this.resetComparison()
    this.renderPreview()
  }

  dismissPair() {
    const pair = this.pair
    if (!pair) return
    this.dismissed.add(this.pairKey(pair.index))
    this.selectIndex(this.selected, true)
  }

  acceptPair() {
    const pair = this.pair
    if (pair && !this.pending && !this.layoutFailed) this.mergeAt(pair.index, pair.section, pair.pages)
  }

  merge() {
    const next = this.sections.find(section => section.id === this.order[this.selected + 1])
    if (!next) return
    const blocks = section => section.blocks || [{ type: section.type, lines: section.lines, style: section.style }]
    const merged = { id: this.section.id, label: this.section.label, type: this.section.type, blocks: [...blocks(this.section), ...blocks(next)] }
    this.mergeAt(this.selected, merged)
  }

  mergeAt(index, section, pages) {
    this.undoState = {
      order: [...this.order], sections: this.sections, occurrences: [...this.occurrences], layout: this.layout,
      index, sequenceDisabled: this.sequenceTarget.disabled, sectionsDisabled: this.sectionsTarget.disabled
    }
    const [first, second] = this.order.splice(index, 2)
    const id = this.order.includes(first) ? crypto.randomUUID() : first
    this.order.splice(index, 0, id)
    this.occurrences.splice(index, 2, this.nextOccurrence++)
    this.sections = [...this.sections.filter(entry => entry.id !== id && (entry.id !== second || this.order.includes(second))), { ...section, id }]
    const mergedPages = { ...this.layout.pages }
    if (pages) mergedPages[id] = pages
    else delete mergedPages[id]
    this.layout = { ...this.layout, pages: mergedPages }
    this.saveSections()
    this.selected = index
    this.page = this.block = 0
    this.changed(index, { keepUndo: true })
  }

  undoMerge() {
    if (!this.undoState) return
    const { order, sections, occurrences, layout, index, sectionsDisabled, sequenceDisabled } = this.undoState
    Object.assign(this, { order, sections, occurrences, layout, selected: index, page: 0, block: 0, undoState: null })
    this.sectionsTarget.value = JSON.stringify(sections)
    this.sequenceTarget.value = JSON.stringify(order)
    this.sectionsTarget.disabled = sectionsDisabled
    this.sequenceTarget.disabled = sequenceDisabled
    this.scheduleRefresh(0)
    this.renderStrip()
    this.selectIndex(index, true)
  }

  saveSections() {
    this.sectionsTarget.value = JSON.stringify(this.sections)
    this.sectionsTarget.disabled = false
  }

  beginTextEdit(event) {
    const field = event.target.closest("[data-block]")
    if (!field || this.activeText) return
    this.block = Number(field.dataset.block)
    const block = this.blocks[this.block]
    const first = Number(field.dataset.first)
    const last = Number(field.dataset.last)
    const original = block.lines.slice(first, last + 1)
    this.activeText = { field, block, first, count: original.length, text: original.join("\n") }
    field.dataset.editing = ""
    field.textContent = this.activeText.text
    document.getSelection()?.collapse(field, field.childNodes.length)
    this.renderFormatting()
  }

  editText(event) {
    if (!this.activeText || this.activeText.field !== event.target) return
    const edit = this.activeText
    const text = edit.field.innerText.replace(/\r/g, "")
    if (edit.text === text) return
    const lines = text.split("\n")
    edit.block.lines.splice(edit.first, edit.count, ...lines)
    edit.count = lines.length
    edit.text = text
    this.editSection()
  }

  endTextEdit(event) {
    if (this.activeText?.field !== event.target) return
    delete event.target.dataset.editing
    this.activeText = null
    if (!this.pending || this.layoutFailed) this.renderPreview()
  }

  finishTextEdit() { this.activeText?.field.blur() }

  get formatting() {
    const block = this.blocks[this.block]
    const style = block?.style || {}
    return {
      bold: style.bold ?? this.themeValue.bold_section_types.includes(block?.type),
      color: style.color ?? this.themeValue.text,
      size: style.size ?? this.themeValue.size
    }
  }

  toggleBold() { this.setStyle("bold", !this.formatting.bold) }
  setColor(event) { this.setStyle("color", event.target.value) }
  setSize(event) { this.setStyle("size", Number(event.target.value)) }

  setStyle(property, value) {
    const block = this.blocks[this.block]
    if (!block) return
    block.style = { ...block.style, [property]: value }
    this.renderFormatting()
    this.editSection()
  }

  editSection() {
    this.undoState = null
    this.saveSections()
    this.scheduleRefresh(160)
    this.renderNotices()
  }

  changePage(event) {
    this.page += event.params.offset
    this.block = this.pages[this.page]?.lines.find(line => line.block !== undefined)?.block ?? 0
    this.resetComparison()
    this.render()
  }

  scheduleRefresh(delay) {
    clearTimeout(this.refreshTimer)
    this.request?.abort()
    this.pending = true
    this.refreshTimer = setTimeout(() => this.refresh(), delay)
  }

  async refresh() {
    this.request?.abort()
    const request = new AbortController()
    this.request = request
    this.pending = true
    try {
      const response = await fetch(this.urlValue, {
        method: "POST", signal: request.signal,
        headers: {
          "Content-Type": "application/json", Accept: "application/json",
          "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content || ""
        },
        body: JSON.stringify({ sections: this.sections, sequence: this.order })
      })
      if (!response.ok) throw new Error()
      const layout = await response.json()
      if (request.signal.aborted) return
      this.layout = layout
      this.layoutFailed = false
    } catch (error) {
      if (!request.signal.aborted) this.layoutFailed = true
    } finally {
      if (!request.signal.aborted) {
        this.pending = false
        this.updateThumbnails()
        this.render()
      }
    }
  }

  render() {
    this.updateSelection()
    this.renderNotices()
    this.renderFormatting()
    this.renderPreview()
  }

  renderStrip() {
    const cards = this.order.map((id, index) => {
      const card = this.thumbnailTarget.content.firstElementChild.cloneNode(true)
      card.querySelector("button").dataset.index = index
      return card
    })
    this.stripTarget.replaceChildren(...cards)
    this.updateThumbnails()
  }

  updateThumbnails() {
    const pairs = new Map(this.layout.pairs.map(({ ids }) => [ids[0], ids[1]]))
    Array.from(this.stripTarget.children).forEach((card, index) => {
      const id = this.order[index]
      const pages = this.layout.pages[id] || []
      const lines = pages[0]?.lines || []
      const signature = JSON.stringify(lines)
      if (signature !== card.dataset.signature) {
        card.querySelector(".projection-rows").replaceChildren(...lines.map(line => this.row(line)))
        card.dataset.signature = signature
      }
      const title = lines.find(line => line.text)?.text || this.sections.find(section => section.id === id)?.label || ""
      card.querySelector("button").setAttribute("aria-label", "Slide " + (index + 1) + ": " + title)
      const suggested = pairs.get(id) === this.order[index + 1] && pairs.has(id) && !this.dismissed.has(this.pairKey(index))
      card.querySelector("[data-caption]").textContent = (index + 1) + (pages.length > 1 ? " · " + pages.length + " pág." : suggested ? " · União" : "")
    })
  }

  updateSelection() {
    Array.from(this.stripTarget.children).forEach((card, index) => {
      const button = card.querySelector("button")
      const selected = index === this.selected
      button.tabIndex = selected ? 0 : -1
      button.setAttribute("aria-pressed", String(selected))
    })
    this.moveBackTarget.disabled = this.selected === 0
    this.moveForwardTarget.disabled = this.selected + 1 >= this.order.length
    this.removeButtonTarget.hidden = this.order.indexOf(this.order[this.selected]) === this.selected
  }

  renderNotices() {
    const pair = this.pair
    this.suggestionTarget.hidden = !pair
    this.acceptTarget.disabled = this.pending || this.layoutFailed
    this.previewToggleTarget.disabled = this.acceptTarget.disabled
    if (pair) this.pairTitleTarget.textContent = "Unir os slides " + (pair.index + 1) + " e " + (pair.index + 2) + "?"
    this.mergeButtonTarget.hidden = Boolean(pair) || this.selected + 1 >= this.order.length
    this.undoRowTarget.hidden = !this.undoState
    this.errorTarget.hidden = !this.layoutFailed
  }

  renderFormatting() {
    const { bold, size, color } = this.formatting
    this.boldTarget.setAttribute("aria-pressed", String(bold))
    this.sizeTarget.value = size
    if (this.colorTarget.value.toLowerCase() !== color.toLowerCase()) this.colorTarget.value = color
    this.formatHintTarget.textContent = this.blocks.length > 1
      ? "Trecho " + (this.block + 1) + " de " + this.blocks.length + " · toque ou clique na letra para editar."
      : "Toque ou clique na letra para editar."
  }

  renderPreview() {
    if (this.activeText) return
    const pair = this.comparing && !this.pending && !this.layoutFailed ? this.pair : null
    this.previewToggleTarget.setAttribute("aria-pressed", String(this.touchComparison))
    this.previewToggleTarget.textContent = this.touchComparison ? "Voltar ao slide" : "Experimentar"
    const heading = pair
      ? "Prévia da união · " + (pair.index + 1) + " e " + (pair.index + 2)
      : "Slide " + (this.selected + 1) + " de " + this.order.length
    if (this.headingTarget.textContent !== heading) this.headingTarget.textContent = heading
    for (const control of [this.boldTarget, this.colorTarget, this.sizeTarget]) control.disabled = Boolean(pair)
    const pages = pair ? pair.pages : this.pages
    this.page = Math.min(this.page, Math.max(0, this.pages.length - 1))
    const lines = pages[pair ? 0 : this.page]?.lines || []
    this.pageControlsTarget.hidden = Boolean(pair) || pages.length < 2
    this.pageLabelTarget.textContent = "Página " + (this.page + 1) + " de " + pages.length
    this.previousPageTarget.disabled = this.page === 0
    this.nextPageTarget.disabled = this.page + 1 >= pages.length
    if (pair) this.previewTarget.replaceChildren(...lines.map(line => this.row(line)))
    else this.previewTarget.replaceChildren(...this.editableRows(lines))
  }

  editableRows(lines) {
    const rows = []
    let text
    for (const line of lines) {
      if (line.block === undefined) {
        rows.push(this.row(line))
        text = undefined
        continue
      }
      if (text?.dataset.block !== String(line.block)) {
        text = this.textField(line.block, line.source_line, line)
        rows.push(text)
      }
      text.dataset.last = line.source_line
      text.append(this.row(line))
    }
    if (!rows.length && this.section) {
      const field = this.textField(this.block, 0, this.formatting)
      field.dataset.last = 0
      rows.push(field)
    }
    return rows
  }

  textField(block, first, style) {
    const field = document.createElement("div")
    field.className = "projection-text"
    field.dataset.block = block
    field.dataset.first = first
    field.contentEditable = "plaintext-only"
    field.setAttribute("role", "textbox")
    field.setAttribute("aria-multiline", "true")
    field.setAttribute("aria-label", this.blocks.length > 1 ? "Editar trecho " + (block + 1) : "Editar letra do slide")
    field.spellcheck = false
    this.styleRow(field, style)
    return field
  }

  row({ text, ...style }) {
    const row = document.createElement("span")
    row.className = "projection-row"
    row.textContent = text
    this.styleRow(row, style)
    return row
  }

  styleRow(element, { bold, color, size }) {
    element.style.fontWeight = bold ? "700" : "400"
    element.style.color = color
    element.style.setProperty("--row-size", size)
  }
}
