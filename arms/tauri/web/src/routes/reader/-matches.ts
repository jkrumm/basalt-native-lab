/**
 * The matches of a query in a rendered document, as ranges. Text is joined per block, so a word split over inline
 * marks or highlight tokens is found and a match never runs from one block into the next.
 */
const BLOCK = 'p, li, h1, h2, h3, h4, h5, h6, td, th, pre, blockquote, figcaption, div, section'

/** What is on screen but no text of the document: the heading anchors and the copy buttons. */
const SKIP = '[data-heading-anchor], button'

export function findRanges(root: HTMLElement, query: string): Range[] {
  if (query === '') return []
  const pattern = new RegExp(query.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'giu')
  const walker = root.ownerDocument.createTreeWalker(root, 4 /* NodeFilter.SHOW_TEXT */)
  const ranges: Range[] = []
  let block: Element | null = null
  let text = ''
  let nodes: { node: Text; at: number }[] = []

  const point = (offset: number, end: boolean) => {
    // An end that falls on a node's boundary belongs to the node before it.
    const { node, at } = nodes.findLast((n) => (end ? n.at < offset : n.at <= offset))!
    return [node, offset - at] as const
  }
  const flush = () => {
    for (const match of text.matchAll(pattern)) {
      const range = root.ownerDocument.createRange()
      range.setStart(...point(match.index, false))
      range.setEnd(...point(match.index + match[0].length, true))
      ranges.push(range)
    }
    text = ''
    nodes = []
  }

  for (let node = walker.nextNode() as Text | null; node; node = walker.nextNode() as Text | null) {
    const parent = node.parentElement!
    if (parent.closest(SKIP)) continue
    const own = parent.closest(BLOCK)
    if (own !== block) flush()
    block = own
    nodes.push({ node, at: text.length })
    text += node.data
  }
  flush()
  return ranges
}
