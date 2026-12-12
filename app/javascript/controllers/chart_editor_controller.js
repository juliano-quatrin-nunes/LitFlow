import { Controller } from "@hotwired/stimulus"

function readLine(source = "") {
  const chords = []
  let lyrics = ""
  let from = 0
  for (const match of source.matchAll(/\[([^\]]+)\]/g)) {
    lyrics += source.slice(from, match.index)
    chords.push({ name: match[1], at: Array.from(lyrics).length })
    from = match.index + match[0].length
  }
  return { lyrics: lyrics + source.slice(from), chords }
}

function writeLine(lyrics, chords) {
  const letters = Array.from(lyrics)
  const pieces = []
  let from = 0
  for (const chord of chords.toSorted((left, right) => left.at - right.at)) {
    pieces.push(letters.slice(from, chord.at).join(""), "[" + chord.name + "]")
    from = chord.at
  }
  pieces.push(letters.slice(from).join(""))
  return pieces.join("")
}

function changeLyrics(line, lyrics) {
  const oldLetters = Array.from(line.lyrics)
  const newLetters = Array.from(lyrics)
  let start = 0
  let end = oldLetters.length
  let newEnd = newLetters.length

  while (start < Math.min(end, newEnd) && oldLetters[start] === newLetters[start]) start++
  while (end > start && newEnd > start && oldLetters[end - 1] === newLetters[newEnd - 1]) {
    end--
    newEnd--
  }

  return line.chords.map(chord => {
    let at = chord.at
    if (at > start) at = at >= end ? at + newEnd - end : Math.min(at, newEnd)
    return { ...chord, at }
  })
}

export default class extends Controller {
  static targets = [
    "visual", "chart", "hint", "status", "error", "errorMessage", "options", "headerActions",
    "pasteButton", "pastePanel", "paste", "originalPaste", "pasteError", "replaceHint", "importButton",
    "sourcePanel", "source", "controlHome", "controls", "lyricControls", "lyricActions", "lyric", "lyricLabel",
    "chordControls", "chord", "addChord", "moveButton", "removeButton", "moveNotice", "moveMessage", "keyboardMove"
  ]
  static values = { url: String }

  connect() {
    this.renderedSource = this.sourceTarget.value
    this.updateHint()
  }

  disconnect() { this.request?.abort() }

  get lines() { return this.sourceTarget.value.split("\n") }

  get canEdit() { return !this.request && this.renderedSource === this.sourceTarget.value }

  openPaste() {
    if (!this.finishInline() || this.request) return
    this.hideControls()
    this.endMove()
    this.optionsTarget.open = false
    this.headerActionsTarget.hidden = true
    this.visualTarget.hidden = true
    this.sourcePanelTarget.hidden = true
    this.pastePanelTarget.hidden = false
    this.replaceHintTarget.hidden = !this.sourceTarget.value.trim()
    this.importButtonTarget.textContent = this.replaceHintTarget.hidden ? "Inserir cifra" : "Substituir cifra"
    this.pasteTarget.focus()
  }

  closePaste() {
    if (this.request) return
    this.pasteTarget.value = ""
    this.pasteErrorTarget.hidden = true
    this.pastePanelTarget.hidden = true
    this.headerActionsTarget.hidden = false
    this.visualTarget.hidden = false
    this.pasteButtonTarget.focus()
  }

  pasteFromClipboard(event) {
    const text = event.clipboardData?.getData("text/plain")
    if (!text || !this.replaceHintTarget.hidden) return
    event.preventDefault()
    this.pasteTarget.value = text
    this.importPaste()
  }

  async importPaste() {
    const pasted = this.pasteTarget.value
    if (this.request || !pasted.trim()) return
    if (await this.refresh({ pasted })) {
      this.closePaste()
      this.announce("Cifra inserida.")
    }
  }

  openSource() {
    if (!this.finishInline() || this.request) return
    this.hideControls()
    this.endMove()
    this.optionsTarget.open = false
    this.headerActionsTarget.hidden = true
    this.pastePanelTarget.hidden = true
    this.visualTarget.hidden = true
    this.sourcePanelTarget.hidden = false
    this.sourceTarget.focus()
  }

  async closeSource() {
    this.sourceTarget.value = this.sourceTarget.value.replace(/\r\n/g, "\n")
    this.sourcePanelTarget.hidden = true
    this.headerActionsTarget.hidden = false
    this.visualTarget.hidden = false
    this.optionsTarget.querySelector("summary").focus()
    if (!this.canEdit) await this.refresh()
  }

  interact(event) {
    if (!this.canEdit) return
    const row = event.target.closest("[data-chart-line]")
    if (!row || event.target.closest(".chart-inline")) return

    const index = Number(row.dataset.chartLine)
    const label = row.dataset.chartLabel === "true"
    const raw = this.lines[index]
    const treatment = event.target.closest("[data-chart-treat-as-lyrics]")
    if (treatment) {
      const original = treatment.dataset.chartTreatAsLyrics
      if (raw === "[" + original.trim() + "]") this.commit(index, original, "Linha mantida como letra.")
      return
    }
    if (event.target.closest("[data-role=import-warning]")) return

    if (this.moving) {
      if (label) return
      const position = this.positionAt(event, row)
      if (position !== null && !event.target.closest("[data-chart-edit]")) this.moveTo(index, position)
      else this.editLyric(index, row)
      return
    }

    if (!this.finishInline() || !this.canEdit) return
    const chord = event.target.closest("[data-chart-chord]")
    if (chord) {
      const line = readLine(raw)
      this.showChord(row, index, line, Number(chord.dataset.chartChord))
    } else {
      this.editLyric(index, row, this.positionAt(event, row))
    }
  }

  positionAt(event, row) {
    if (!event.detail) return null
    const point = document.caretPositionFromPoint?.(event.clientX, event.clientY)
    const range = point ? null : document.caretRangeFromPoint?.(event.clientX, event.clientY)
    const node = point?.offsetNode || range?.startContainer
    const offset = point?.offset ?? range?.startOffset
    const span = node?.parentElement?.closest("[data-chart-position]")
    if (span && row.contains(span) && node.nodeType === Node.TEXT_NODE) {
      return Number(span.dataset.chartPosition) + Array.from(node.textContent.slice(0, offset)).length
    }
    const target = event.target.closest("[data-chart-position]") ||
      event.target.closest("[data-chart-chord]")?.parentElement.nextElementSibling
    if (target?.hasAttribute("data-chart-position")) return Number(target.dataset.chartPosition)
    return null
  }

  newLine() {
    if (this.finishInline() && this.canEdit && !this.moving) this.editLyric(this.nextLineIndex(), null)
  }

  newSection() {
    if (this.finishInline() && this.canEdit && !this.moving) this.editLyric(this.nextLineIndex(), null, null, true)
  }

  nextLineIndex() {
    const lines = this.lines
    return lines.at(-1) === "" ? lines.length - 1 : lines.length
  }

  editLyric(index, row, position = null, label = row?.dataset.chartLabel === "true") {
    this.active = { index, row, label, kind: "lyric" }
    const raw = this.lines[index] || ""
    const value = label ? raw.trim().replace(/^\[(.*)\]$|^(.+):$/, "$1$2") : readLine(raw).lyrics

    this.placeControls(row)
    this.lyricControlsTarget.hidden = false
    this.chordControlsTarget.hidden = true
    this.lyricLabelTarget.textContent = label ? "Nome da seção" : "Letra"
    this.lyricTarget.readOnly = Boolean(this.moving)
    this.lyricActionsTarget.hidden = Boolean(this.moving)
    this.keyboardMoveTarget.hidden = !this.moving
    this.addChordTarget.hidden = label
    this.lyricTarget.value = value
    this.lyricTarget.focus()
    const caret = position === null ? (this.moving ? 0 : value.length) : Array.from(value).slice(0, position).join("").length
    this.lyricTarget.setSelectionRange(caret, caret)
  }

  positionCursor(event) {
    if (!this.moving) return
    const field = this.lyricTarget
    const letters = Array.from(field.value)
    const current = Array.from(field.value.slice(0, field.selectionStart)).length
    const positions = { Home: 0, End: letters.length, ArrowLeft: current - 1, ArrowRight: current + 1 }
    if (!(event.key in positions)) return
    event.preventDefault()
    const position = Math.max(0, Math.min(positions[event.key], letters.length))
    const start = letters.slice(0, position).join("").length
    field.setSelectionRange(start, start + (letters[position]?.length || 0))
  }

  applyLyric(event) {
    event?.preventDefault()
    if (this.moving) return this.moveToCursor()
    if (this.active?.kind !== "lyric") return
    const { index, label } = this.active
    const value = this.lyricTarget.value
    if (label && /[\[\]]/.test(value)) return this.invalid(this.lyricTarget, "Use um nome de seção sem colchetes.")
    if (!label && /\[[^\]]+\]/.test(value)) return this.invalid(this.lyricTarget, "Use Adicionar acorde para inserir acordes.")
    this.lyricTarget.setCustomValidity("")
    const line = readLine(this.lines[index])
    this.commit(index, label && value.trim() ? "[" + value.trim() + "]" : writeLine(value, label ? [] : changeLyrics(line, value)))
    return true
  }

  addChord() {
    const { index, row } = this.active
    const lyrics = this.lyricTarget.value
    if (/\[[^\]]+\]/.test(lyrics)) return this.invalid(this.lyricTarget, "Use Adicionar acorde para inserir acordes.")
    const at = Array.from(lyrics.slice(0, this.lyricTarget.selectionStart)).length
    const line = readLine(this.lines[index])
    this.showChord(row, index, { lyrics, chords: changeLyrics(line, lyrics) }, null, at)
  }

  showChord(row, index, line, chordIndex, at) {
    const chord = chordIndex === null ? null : line.chords[chordIndex]
    this.active = { index, row, line, chordIndex, at: chord?.at ?? at, kind: "chord" }
    this.placeControls(row)
    this.lyricControlsTarget.hidden = true
    this.chordControlsTarget.hidden = false
    this.moveButtonTarget.hidden = !chord
    this.removeButtonTarget.hidden = !chord
    this.chordTarget.setCustomValidity("")
    this.chordTarget.value = chord?.name || ""
    if (chord && matchMedia("(pointer: coarse)").matches) {
      this.moveButtonTarget.focus({ preventScroll: true })
    } else {
      this.chordTarget.focus()
      this.chordTarget.select()
    }
  }

  applyChord(event) {
    event?.preventDefault()
    if (this.active?.kind !== "chord") return
    const name = this.chordTarget.value.trim()
    if (!name || /[\s\[\]]/.test(name)) return this.invalid(this.chordTarget, "Digite um acorde, como Am ou G/B.")
    this.chordTarget.setCustomValidity("")
    const { index, line, chordIndex, at } = this.active
    const chords = line.chords.slice()
    if (chordIndex === null) chords.push({ name, at })
    else chords[chordIndex] = { name, at }
    this.commit(index, writeLine(line.lyrics, chords))
    return true
  }

  removeChord() {
    const { index, line, chordIndex } = this.active
    this.commit(index, writeLine(line.lyrics, line.chords.filter((_, offset) => offset !== chordIndex)))
  }

  beginMove() {
    const { index, line, chordIndex, row } = this.active
    this.moving = { index, chordIndex, chord: line.chords[chordIndex] }
    this.hideControls()
    this.statusTarget.hidden = true
    this.moveMessageTarget.textContent = "Toque na letra onde quer colocar " + this.moving.chord.name + "."
    this.moveNoticeTarget.hidden = false
    this.chartTarget.dataset.moving = ""
    row.querySelector("[data-chart-edit]").focus({ preventScroll: true })
  }

  moveToCursor() {
    const position = Array.from(this.lyricTarget.value.slice(0, this.lyricTarget.selectionStart)).length
    this.moveTo(this.active.index, position)
  }

  moveTo(index, at) {
    if (!this.moving) return
    const { index: from, chordIndex, chord } = this.moving
    const lines = this.lines
    const previous = readLine(lines[from])
    previous.chords.splice(chordIndex, 1)
    const next = from === index ? previous : readLine(lines[index])
    if (from !== index) lines[from] = writeLine(previous.lyrics, previous.chords)
    next.chords.push({ name: chord.name, at })
    lines[index] = writeLine(next.lyrics, next.chords)
    this.endMove()
    this.updateSource(lines, index, "Acorde movido.")
  }

  endMove() {
    this.moving = null
    this.moveNoticeTarget.hidden = true
    delete this.chartTarget.dataset.moving
  }

  escape(event) {
    if (this.pastePanelTarget.hidden && this.sourcePanelTarget.hidden && !this.active && !this.moving) return
    event?.preventDefault()
    if (!this.pastePanelTarget.hidden) return this.closePaste()
    if (!this.sourcePanelTarget.hidden) return this.closeSource()
    const row = this.active?.row
    this.hideControls()
    this.endMove()
    row?.querySelector("[data-chart-edit]")?.focus()
  }

  invalid(field, message) {
    field.setCustomValidity(message)
    field.reportValidity()
    field.setCustomValidity("")
    return false
  }

  placeControls(row) {
    if (row) row.after(this.controlsTarget)
    else this.controlHomeTarget.append(this.controlsTarget)
    this.controlsTarget.hidden = false
  }

  hideControls() {
    this.controlsTarget.hidden = true
    this.controlHomeTarget.append(this.controlsTarget)
    this.active = null
  }

  commit(index, value, message) {
    const lines = this.lines
    if (index === lines.length && this.active?.label) lines[index++] = ""
    lines[index] = value
    this.updateSource(lines, index, message)
  }

  updateSource(lines, focus, message) {
    const source = lines.join("\n")
    this.hideControls()
    this.sourceTarget.value = source
    if (this.canEdit) return
    this.refresh({ focus, message })
  }

  prepare(event) {
    if (!this.pastePanelTarget.hidden) {
      event.preventDefault()
      this.pasteTarget.focus()
    } else if (!this.finishInline()) event.preventDefault()
  }

  finishInline() {
    if (!this.active || this.moving) return true
    return this.active.kind === "chord" ? this.applyChord() : this.applyLyric()
  }

  retry() { this.refresh() }

  async refresh({ pasted, focus, message } = {}) {
    if (this.request) return false
    const request = new AbortController()
    this.request = request
    const source = this.sourceTarget.value
    const payload = { repertoire_music: { content_raw: source } }
    if (pasted !== undefined) payload.pasted_chart = pasted
    this.errorTarget.hidden = true
    this.pasteErrorTarget.hidden = true
    this.chartTarget.setAttribute("aria-busy", "true")
    this.chartTarget.inert = true
    this.importButtonTarget.disabled = true
    this.pasteTarget.readOnly = true
    try {
      const response = await fetch(this.urlValue, {
        method: "POST", signal: request.signal,
        headers: {
          "Content-Type": "application/json", Accept: "application/json",
          "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content || ""
        },
        body: JSON.stringify(payload)
      })
      if (!response.ok) throw new Error()
      const result = await response.json()
      if (request.signal.aborted || source !== this.sourceTarget.value) return false
      this.showPreview(result, pasted)
      this.chartTarget.inert = false
      if (focus !== undefined) this.chartTarget.querySelector('[data-chart-line="' + focus + '"] [data-chart-edit]')?.focus({ preventScroll: true })
      if (message) this.announce(message)
      return true
    } catch {
      if (!request.signal.aborted) {
        const error = pasted === undefined ? this.errorMessageTarget : this.pasteErrorTarget
        error.textContent = pasted === undefined ? "A cifra foi mantida. Não foi possível atualizar a visualização." : "Não foi possível inserir a cifra. Tente novamente."
        if (pasted === undefined) this.errorTarget.hidden = false
        else this.pasteErrorTarget.hidden = false
      }
      return false
    } finally {
      this.request = null
      this.chartTarget.removeAttribute("aria-busy")
      this.chartTarget.inert = this.renderedSource !== this.sourceTarget.value
      this.importButtonTarget.disabled = false
      this.pasteTarget.readOnly = false
    }
  }

  showPreview(result, pasted) {
    const before = this.renderedSource.split("\n")
    const after = result.source.split("\n")
    const warnings = Array.from(this.chartTarget.querySelectorAll("[data-role=import-warning]"))
    this.hideControls()
    this.chartTarget.innerHTML = result.preview
    this.renderedSource = result.source
    this.sourceTarget.value = result.source
    if (pasted !== undefined) {
      this.originalPasteTarget.value = pasted
      this.originalPasteTarget.disabled = false
    } else {
      for (const warning of warnings) {
        const index = Number(warning.parentElement.dataset.chartLine)
        if (before[index] === after[index]) this.chartTarget.querySelector('[data-chart-line="' + index + '"]')?.append(warning)
      }
    }
    this.updateHint()
  }

  announce(message) {
    this.statusTarget.hidden = false
    this.statusTarget.textContent = message
  }

  updateHint() {
    const hasChart = this.chartTarget.querySelector("[data-chart-line]")
    this.hintTarget.textContent = hasChart ? "Toque na letra ou em um acorde para editar." : "Cole uma cifra ou adicione a primeira linha."
  }
}
