import { Controller } from '@hotwired/stimulus'

export default class SlideSectionsController extends Controller {
  static targets = ['card', 'hiddenField']
  static values = { hiddenName: String }

  serialize () {
    if (!this.hasHiddenFieldTarget) return

    const current = new Map(JSON.parse(this.hiddenFieldTarget.value).map(section => [section.id, section]))
    const sections = this.cardTargets.map(card => {
      const section = current.get(card.dataset.sectionId)
      const blocks = Array.from(card.querySelectorAll("[data-slide-block]"), (block, index) => {
        const original = section.blocks?.[index] || section
        const text = block.querySelector('[data-slide-section-editor-target="linesField"]').value
        return {
          type: block.querySelector('[data-slide-section-editor-target="typeField"]').value,
          lines: text ? text.split("\n") : [],
          style: original.style
        }
      })
      const label = card.querySelector('[data-slide-section-editor-target="labelField"]').value
      return section.blocks
        ? { ...section, label, type: blocks[0].type, blocks }
        : { ...section, label, ...blocks[0] }
    })

    this.hiddenFieldTarget.value = JSON.stringify(sections)
  }
}
