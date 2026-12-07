import { Controller } from "@hotwired/stimulus"
import Sortable from "sortablejs"
import { readSlideText, selectedSlices } from "slide_text"

export default class extends Controller {
  static targets = [
    "sections", "sequence", "strip", "thumbnail", "suggestion", "pairTitle", "accept", "previewToggle",
    "error", "undoRow", "heading", "mergeButton", "preview", "pageControls", "pageSelect", "toolbar", "bold", "italic", "color", "size"
  ]

  static values = { layout: Object, theme: Object, url: String }

  connect() {
    this.sections = JSON.parse(this.sectionsTarget.value)
    const sectionIds = new Set(this.sections.map(section => section.id))
    this.order = JSON.parse(this.sequenceTarget.value).filter(id => sectionIds.has(id))
    this.occurrences = this.order.map((_, index) => index)
    const originals = new Set()
    this.copies = new Set(this.occurrences.filter(index => {
      const id = this.order[index]
      if (originals.has(id)) return true
      originals.add(id)
      return false
    }))
    this.nextOccurrence = this.occurrences.length
    this.dismissed = new Set()
    this.layout = this.layoutValue
    this.element.style.setProperty("--projection-case", {
      upper_case: "uppercase",
      lower_case: "lowercase"
    }[this.themeValue.case] || "none")
    this.selected = this.page = this.block = 0
    this.renderStrip()
    this.render()
    this.sortable = Sortable.create(this.stripTarget, {
      handle: ".slide-drag-handle",
      direction: () => getComputedStyle(this.stripTarget).flexDirection === "column" ? "vertical" : "horizontal",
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

  occurrenceIndex(event) { return Number(event.currentTarget.closest(".slide-thumb").dataset.index) }

  select(event) { this.selectIndex(this.occurrenceIndex(event), true) }

  navigate(event) {
    if (event.ctrlKey || event.metaKey || event.shiftKey) return
    const offsets = { ArrowUp: -1, ArrowLeft: -1, ArrowDown: 1, ArrowRight: 1 }
    const offset = offsets[event.key]
    const index = this.occurrenceIndex(event)
    if (offset) {
      event.preventDefault()
      if (event.altKey) this.move(index, index + offset)
      else this.selectIndex(index + offset, true)
    } else if (event.key === "Home" || event.key === "End") {
      event.preventDefault()
      this.selectIndex(event.key === "Home" ? 0 : this.order.length - 1, true)
    }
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

  duplicate(event) {
    const index = this.occurrenceIndex(event)
    const copy = this.nextOccurrence++
    this.copies.add(copy)
    this.occurrences.splice(index + 1, 0, copy)
    this.order.splice(index + 1, 0, this.order[index])
    this.changed(index + 1)
  }

  remove(event) {
    const index = this.occurrenceIndex(event)
    if (!this.copies.delete(this.occurrences[index])) return
    this.occurrences.splice(index, 1)
    this.order.splice(index, 1)
    this.changed(Math.min(index, this.order.length - 1))
  }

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
      this.finishTextEdit()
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
    this.previewTarget.closest(".slide-canvas").scrollIntoView({ block: "center" })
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
    this.updateThumbnails()
    this.selectIndex(this.selected, true)
  }

  acceptPair() {
    const pair = this.pair
    if (pair && !this.pending && !this.layoutFailed) this.mergeAt(pair.index, pair.section, pair.pages)
  }

  merge() {
    const next = this.sections.find(section => section.id === this.order[this.selected + 1])
    if (!next) return
    const blocks = section => section.blocks || [{ type: section.type, lines: section.lines, style: section.style, styled_lines: section.styled_lines }]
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
    const original = (block.lines ||= []).slice(first, last + 1)
    const marked = new Map((block.styled_lines || []).map(line => [line.line, line.runs]))
    this.activeText = {
      field, block, first, count: original.length, base: this.blockStyle(block),
      projected: Array.from(field.childNodes), projectedStyle: field.getAttribute("style")
    }
    field.dataset.editing = ""
    this.styleRow(field, this.activeText.base)
    field.replaceChildren(...original.flatMap((text, index) => {
      const runs = marked.get(first + index)
      const nodes = runs?.map(run => this.editorRun({ ...run, text: this.applyCase(run.text) })) ||
        [document.createTextNode(this.applyCase(text))]
      return index === 0 ? nodes : [document.createTextNode("\n"), ...nodes]
    }))
  }

  editText() {
    const edit = this.activeText
    if (!edit) return
    const runsByLine = readSlideText(edit.field).map(runs => this.caseRuns(runs))
    const lines = runsByLine.map(runs => runs.map(run => run.text).join(""))
    const marked = runsByLine.flatMap((runs, index) =>
      runs.some(({ text, ...marks }) => Object.keys(marks).length) ? [{ line: edit.first + index, runs }] : []
    )
    const old = edit.block.styled_lines || []
    const delta = lines.length - edit.count
    const before = old.filter(({ line }) => line < edit.first)
    const after = old.filter(({ line }) => line >= edit.first + edit.count).map(entry => ({ ...entry, line: entry.line + delta }))
    const styled = [...before, ...marked, ...after]
    if (JSON.stringify(lines) === JSON.stringify(edit.block.lines.slice(edit.first, edit.first + edit.count)) &&
        JSON.stringify(styled) === JSON.stringify(old)) return

    edit.block.lines.splice(edit.first, edit.count, ...lines)
    edit.count = lines.length
    if (styled.length) edit.block.styled_lines = styled
    else delete edit.block.styled_lines
    for (const block of this.blocks) {
      block.lines = (block.lines || []).map(line => this.applyCase(line))
      if (block.styled_lines) {
        block.styled_lines = block.styled_lines.map(line => ({ ...line, runs: this.caseRuns(line.runs) }))
      }
    }
    this.editSection()
  }

  caseRuns(runs) { return runs.map(run => ({ ...run, text: this.applyCase(run.text) })) }

  applyCase(text) {
    if (this.themeValue.case === "upper_case") return text.toUpperCase()
    if (this.themeValue.case === "lower_case") return text.toLowerCase()
    return text
  }

  endTextEdit(event) {
    const next = event.relatedTarget
    if (this.activeText?.field !== event.target || !next || this.toolbarTarget.contains(next)) return
    this.endActiveText(this.previewTarget.contains(next))
  }

  leaveToolbar(event) {
    const next = event.relatedTarget
    if (next && !this.toolbarTarget.contains(next) && next !== this.activeText?.field) {
      this.endActiveText(this.previewTarget.contains(next))
    }
  }

  endActiveText(switchingText = false) {
    if (!this.activeText) return
    const { field, projected, projectedStyle } = this.activeText
    delete field.dataset.editing
    this.activeText = null
    this.hideToolbar()
    if (switchingText) {
      field.setAttribute("style", projectedStyle)
      field.replaceChildren(...projected)
    } else if (!this.pending || this.layoutFailed) {
      this.renderPreview()
    }
  }

  outsideSelection(event) {
    if (this.activeText && !this.toolbarTarget.contains(event.target) &&
        !this.previewTarget.contains(event.target.closest?.("[data-block]") || null)) this.finishTextEdit()
  }

  finishTextEdit() {
    if (!this.activeText) return
    if (this.toolbarTarget.contains(document.activeElement)) document.activeElement.blur()
    this.activeText?.field.blur()
    this.endActiveText()
  }

  blockStyle(block) {
    return {
      bold: this.themeValue.bold_section_types.includes(block?.type),
      italic: false,
      color: this.themeValue.text,
      size: this.themeValue.size,
      ...block?.style
    }
  }

  editorRun({ text, ...marks }) {
    if (!Object.keys(marks).length) return document.createTextNode(text)
    const element = this.run({ ...this.activeText.base, ...marks, text })
    element.dataset.slideMarks = JSON.stringify(marks)
    return element
  }

  startSelection(event) {
    this.toolbarInteraction = false
    this.selecting = event.pointerType === "mouse"
  }

  finishSelection() {
    if (!this.selecting) return
    this.selecting = false
    this.selectionChanged()
  }

  selectionChanged() {
    if (!this.activeText || this.selecting) return
    if (this.toolbarInteraction || this.toolbarTarget.contains(document.activeElement)) return
    const selection = document.getSelection()
    if (!selection?.rangeCount || selection.isCollapsed) return this.hideToolbar()
    const range = selection.getRangeAt(0)
    if (!this.activeText.field.contains(range.commonAncestorContainer)) return this.hideToolbar()

    this.selectedText = range.cloneRange()
    this.renderFormatting()
    this.toolbarTarget.hidden = false
    if (this.toolbarTarget.showPopover && !this.toolbarTarget.matches(":popover-open")) this.toolbarTarget.showPopover()
    this.positionToolbar()
  }

  positionToolbar() {
    if (this.toolbarTarget.hidden || !this.selectedText) return
    const anchor = this.selectedText.getClientRects()[0]
    if (!anchor) return
    const { offsetWidth: width, offsetHeight: height, style } = this.toolbarTarget
    const viewport = window.visualViewport
    const left = viewport?.offsetLeft || 0
    const top = viewport?.offsetTop || 0
    const right = left + (viewport?.width || document.documentElement.clientWidth)
    const centered = (anchor.left + anchor.right - width) / 2
    style.left = Math.max(left + 8, Math.min(centered, right - width - 8)) + "px"
    style.top = Math.max(top + 8, anchor.top - height - 8) + "px"
  }

  hideToolbar() {
    this.selectedText = null
    this.toolbarInteraction = false
    if (this.toolbarTarget.hidePopover && this.toolbarTarget.matches(":popover-open")) this.toolbarTarget.hidePopover()
    this.toolbarTarget.hidden = true
  }

  keepTextSelection(event) {
    if (event.target.closest("button")) event.preventDefault()
    else this.toolbarInteraction = true
  }

  closeToolbar(event) {
    event.preventDefault()
    this.activeText?.field.focus()
    const selection = document.getSelection()
    if (selection?.rangeCount) selection.collapseToEnd()
    this.hideToolbar()
  }

  pasteText(event) {
    event.preventDefault()
    const text = (event.clipboardData || event.dataTransfer)?.getData("text/plain")
    if (text) document.execCommand("insertText", false, text)
  }

  textShortcut(event) {
    if (event.key === "Escape") {
      event.preventDefault()
      this.finishTextEdit()
    } else if (event.altKey && event.key === "F10" && this.selectedText) {
      event.preventDefault()
      this.boldTarget.focus()
    } else if ((event.metaKey || event.ctrlKey) && !event.altKey && !event.shiftKey) {
      const property = { b: "bold", i: "italic" }[event.key.toLowerCase()]
      if (property) {
        event.preventDefault()
        this.selectionChanged()
        this.toggleMark(property)
      }
    }
  }

  selectionValue(property) {
    if (!this.activeText || !this.selectedText) return
    const { field, base } = this.activeText
    const slices = selectedSlices(field, this.selectedText)
    const values = new Set(slices.map(({ marks }) => marks[property] ?? base[property]))
    if (values.size === 1) return values.values().next().value
  }

  toggleMark(property) { this.setMark(property, this.selectionValue(property) !== true) }
  toggleBold() { this.toggleMark("bold") }
  toggleItalic() { this.toggleMark("italic") }
  setColor(event) { this.setMark("color", event.params.color) }
  setSize(event) { this.setMark("size", Number(event.target.value)) }

  setMark(property, value) {
    if (!this.activeText || !this.selectedText) return
    const { field } = this.activeText
    const slices = selectedSlices(field, this.selectedText)
    if (!slices.length) return
    field.focus({ preventScroll: true })
    const updated = slices.map(({ node, start, end, marks }) => {
      const styled = this.editorRun({ ...marks, [property]: value, text: node.data.slice(start, end) })
      const selected = styled.firstChild
      const parent = node.parentElement
      if (start === 0 && end === node.length && parent.dataset.slideMarks && parent.childNodes.length === 1) {
        parent.replaceWith(styled)
      } else {
        const after = node.splitText(end)
        node.splitText(start).replaceWith(styled)
        if (!after.data) after.remove()
        if (!node.data) node.remove()
      }
      return selected
    })
    const range = new Range()
    range.setStart(updated[0], 0)
    range.setEnd(updated.at(-1), updated.at(-1).length)
    const selection = document.getSelection()
    selection.removeAllRanges()
    selection.addRange(range)
    this.editText()
    this.toolbarInteraction = false
    this.selectionChanged()
  }

  editSection() {
    this.undoState = null
    this.saveSections()
    this.scheduleRefresh(160)
    this.renderNotices()
  }

  changePage(event) {
    this.page = Number(event.target.value)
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
    this.renderPreview()
  }

  renderStrip() {
    const cards = this.order.map((id, index) => {
      const card = this.thumbnailTarget.content.firstElementChild.cloneNode(true)
      card.dataset.index = index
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
      const number = index + 1
      const suggested = pairs.get(id) === this.order[index + 1] && pairs.has(id) && !this.dismissed.has(this.pairKey(index))
      const button = card.querySelector(".slide-thumb-select")
      button.setAttribute("aria-label", "Slide " + number + ": " + title)
      button.title = suggested ? "União sugerida" : title
      const caption = card.querySelector("[data-caption]")
      caption.textContent = String(number)
      caption.toggleAttribute("data-suggested", suggested)
      card.querySelector("[data-duplicate]").setAttribute("aria-label", "Duplicar slide " + number)
      const remove = card.querySelector("[data-remove]")
      remove.setAttribute("aria-label", "Excluir cópia do slide " + number)
      remove.hidden = !this.copies.has(this.occurrences[index])
    })
  }

  updateSelection() {
    Array.from(this.stripTarget.children).forEach((card, index) => {
      const selected = index === this.selected
      const button = card.querySelector(".slide-thumb-select")
      button.setAttribute("aria-pressed", String(selected))
      card.querySelectorAll("button").forEach(control => { control.tabIndex = selected ? 0 : -1 })
    })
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
    this.boldTarget.setAttribute("aria-pressed", String(this.selectionValue("bold") === true))
    this.italicTarget.setAttribute("aria-pressed", String(this.selectionValue("italic") === true))
    this.sizeTarget.value = this.selectionValue("size") ?? ""
    const color = this.selectionValue("color")?.toUpperCase()
    this.colorTargets.forEach(button => {
      button.setAttribute("aria-pressed", String(button.dataset.slideWorkspaceColorParam === color))
    })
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
    const pages = pair ? pair.pages : this.pages
    this.page = Math.min(this.page, Math.max(0, this.pages.length - 1))
    const lines = pages[pair ? 0 : this.page]?.lines || []
    this.pageControlsTarget.hidden = Boolean(pair) || pages.length < 2
    if (this.pageSelectTarget.options.length !== pages.length) {
      this.pageSelectTarget.replaceChildren(...pages.map((_, index) => new Option((index + 1) + " de " + pages.length, index)))
    }
    this.pageSelectTarget.value = this.page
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
      const field = this.textField(this.block, 0, this.blockStyle(this.blocks[this.block]))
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
    field.contentEditable = "true"
    field.setAttribute("role", "textbox")
    field.setAttribute("aria-multiline", "true")
    field.setAttribute("aria-label", this.blocks.length > 1 ? "Editar trecho " + (block + 1) : "Editar letra do slide")
    field.spellcheck = false
    this.styleRow(field, style)
    return field
  }

  row({ text, runs, ...style }) {
    const row = document.createElement("span")
    row.className = "projection-row"
    if (runs?.length) row.append(...runs.map(fragment => this.run(fragment)))
    else row.textContent = text
    this.styleRow(row, style)
    return row
  }

  run({ text, ...style }) {
    const run = document.createElement("span")
    run.className = "projection-run"
    run.textContent = text
    this.styleRow(run, style)
    return run
  }

  styleRow(element, { bold, italic, color, size }) {
    element.style.fontWeight = bold ? "700" : "400"
    element.style.fontStyle = italic ? "italic" : "normal"
    element.style.color = color
    element.style.setProperty("--row-size", size)
  }
}
