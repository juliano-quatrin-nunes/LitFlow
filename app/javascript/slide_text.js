export function marksAt(field, node) {
  const marks = {}
  for (let element = node.parentElement; element && element !== field; element = element.parentElement) {
    if (element.dataset.slideMarks) Object.assign(marks, { ...JSON.parse(element.dataset.slideMarks), ...marks })
  }
  return marks
}

export function selectedSlices(field, range) {
  const slices = []
  const walker = document.createTreeWalker(field, NodeFilter.SHOW_TEXT)
  for (let node = walker.nextNode(); node; node = walker.nextNode()) {
    if (!range.intersectsNode(node)) continue
    const start = node === range.startContainer ? range.startOffset : 0
    const end = node === range.endContainer ? range.endOffset : node.length
    if (end > start) slices.push({ node, start, end, marks: marksAt(field, node) })
  }
  return slices
}

export function readSlideText(field) {
  const lines = [[]]

  function append(text, marks) {
    text.replace(/\r/g, "").split("\n").forEach((part, index) => {
      if (index > 0) lines.push([])
      if (!part) return
      const row = lines.at(-1)
      const previous = row.at(-1)
      if (previous && ["bold", "italic", "color", "size"].every(property => previous[property] === marks[property])) {
        previous.text += part
      } else {
        row.push({ ...marks, text: part })
      }
    })
  }

  function visit(element) {
    for (const node of element.childNodes) {
      if (node.nodeType === Node.TEXT_NODE) {
        append(node.data, marksAt(field, node))
        continue
      }
      // Browsers use a trailing BR as a caret placeholder on an empty line.
      if (node.nodeName === "BR") {
        if (node.nextSibling) lines.push([])
        continue
      }
      if (node.matches?.("div, p")) {
        if (node.previousSibling && node.previousSibling.nodeName !== "BR") lines.push([])
        visit(node)
        if (node.nextSibling && !node.nextSibling.matches?.("div, p")) lines.push([])
      } else if (node.nodeType === Node.ELEMENT_NODE) {
        visit(node)
      }
    }
  }

  visit(field)
  return lines
}
