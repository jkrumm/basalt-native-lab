// The corpus as the Reader shows it: sections cut at heading levels 1 to 3, each one row of the list and one text view,
// so a selection spans its blocks. Pure, so it is tested without the app.
import { marked, type Token, type Tokens } from 'marked'
import { highlight, type CodeTint } from './highlight'

export type Font = 'body' | 'strong' | 'emphasis' | 'code' | 'codeblock' | 'h1' | 'h2' | 'h3' | 'gap'

export type Tint = CodeTint | 'link'

export interface Segment {
  text: string
  font: Font
  tint: Tint
  /** Where the paragraph's wrapped lines start, and how far left of that its first line does. */
  indent: number
  hang: number
  block?: boolean
  inline?: boolean
  link?: string
}

export interface Section {
  level: number
  title: string
  segments: Segment[]
  /** The text as shown, which find counts over. */
  plain: string
}

interface Place {
  indent: number
  tint: Tint
}

type Style = Partial<Segment> & { font: Font; tint: Tint }

const ENTITIES: Record<string, string> = { '&amp;': '&', '&lt;': '<', '&gt;': '>', '&quot;': '"', '&#39;': "'" }
const unescape = (text: string) => text.replace(/&(amp|lt|gt|quot|#39);/g, (entity) => ENTITIES[entity]!)

/** A source line break inside a block is a space. */
const flow = (text: string) => unescape(text).replace(/\n/g, ' ')

function inline(tokens: Token[], style: Style, place: Place, out: Segment[]) {
  const push = (text: string, over: Partial<Style> = {}) => {
    if (text) out.push({ indent: place.indent, hang: 0, ...style, ...over, text })
  }
  for (const token of tokens) {
    switch (token.type) {
      case 'strong':
        inline((token as Tokens.Strong).tokens, { ...style, font: 'strong' }, place, out)
        break
      case 'em':
        inline((token as Tokens.Em).tokens, { ...style, font: 'emphasis' }, place, out)
        break
      case 'codespan':
        push(flow((token as Tokens.Codespan).text), { font: style.font.startsWith('h') ? style.font : 'code', inline: true })
        break
      case 'link': {
        const link = token as Tokens.Link
        // The book's links between its own pages lead nowhere here.
        const url = /^https?:/.test(link.href) ? link.href : undefined
        inline(link.tokens, url ? { ...style, tint: 'link', link: url } : style, place, out)
        break
      }
      case 'br':
        push('\n')
        break
      case 'html':
        break
      default: {
        const text = token as Tokens.Text
        if (text.tokens) inline(text.tokens, style, place, out)
        else push(flow(text.text ?? ''))
      }
    }
  }
}

const gap = (out: Segment[], indent: number) => {
  out.push({ text: '\n', font: 'body', tint: 'ink', indent, hang: 0 }, { text: '\n', font: 'gap', tint: 'ink', indent, hang: 0 })
}

function table(token: Tokens.Table, place: Place, out: Segment[]) {
  const rows = [token.header, ...token.rows].map((row) =>
    row.map((cell) => {
      const runs: Segment[] = []
      inline(cell.tokens, { font: 'body', tint: 'ink' }, place, runs)
      return runs.map((run) => run.text).join('')
    }),
  )
  const widths = rows[0]!.map((_, column) => Math.max(...rows.map((row) => row[column]!.length)))
  const lines = rows.map((row) => row.map((cell, column) => cell.padEnd(widths[column]!)).join('  ').trimEnd())
  out.push({ text: lines.join('\n'), font: 'codeblock', tint: place.tint, indent: place.indent + 8, hang: 0, block: true })
}

function blocks(tokens: Token[], place: Place, out: Segment[]) {
  for (const token of tokens) {
    switch (token.type) {
      case 'heading': {
        const heading = token as Tokens.Heading
        inline(heading.tokens, { font: heading.depth === 1 ? 'h1' : heading.depth === 2 ? 'h2' : 'h3', tint: place.tint }, place, out)
        gap(out, place.indent)
        break
      }
      case 'paragraph':
      case 'text': {
        const paragraph = token as Tokens.Paragraph
        const before = out.length
        inline(paragraph.tokens ?? [paragraph], { font: 'body', tint: place.tint }, place, out)
        if (out.length > before) gap(out, place.indent)
        break
      }
      case 'code': {
        const code = token as Tokens.Code
        for (const stretch of highlight(code.text, code.lang ?? '')) {
          out.push({ ...stretch, font: 'codeblock', indent: place.indent + 8, hang: 0, block: true })
        }
        gap(out, place.indent)
        break
      }
      case 'blockquote':
        blocks((token as Tokens.Blockquote).tokens, { indent: place.indent + 16, tint: 'muted' }, out)
        break
      case 'list': {
        const list = token as Tokens.List
        list.items.forEach((item, index) => {
          const indent = place.indent + 22
          out.push({ text: list.ordered ? `${Number(list.start || 1) + index}. ` : '•  ', font: 'body', tint: 'muted', indent, hang: 22 })
          const from = out.length
          blocks(item.tokens, { ...place, indent }, out)
          // The item's first paragraph shares the marker's line, so it takes its hang.
          for (let i = from; i < out.length && !out[i]!.text.endsWith('\n'); i++) out[i]!.hang = 22
          if (!list.loose && index < list.items.length - 1 && out.at(-1)?.font === 'gap') out.pop()
        })
        if (out.at(-1)?.font !== 'gap') gap(out, place.indent)
        break
      }
      case 'table':
        table(token as Tokens.Table, place, out)
        gap(out, place.indent)
        break
    }
  }
}

function section(tokens: Token[]): Section | undefined {
  const segments: Segment[] = []
  blocks(tokens, { indent: 0, tint: 'ink' }, segments)
  while (segments.at(-1)?.text === '\n') segments.pop()
  if (segments.length === 0) return undefined
  const first = tokens.find((token) => token.type === 'heading') as Tokens.Heading | undefined
  const heading: Segment[] = []
  if (first) inline(first.tokens, { font: 'body', tint: 'ink' }, { indent: 0, tint: 'ink' }, heading)
  return {
    level: first?.depth ?? 0,
    title: heading.map((run) => run.text).join(''),
    segments,
    plain: segments.map((run) => run.text).join(''),
  }
}

/** Every chapter's sections in reading order. A `#` inside a fence is code, which the lexer knows. */
export function parseChapters(chapters: readonly string[]): Section[] {
  return chapters.flatMap((markdown) => {
    const groups: Token[][] = [[]]
    for (const token of marked.lexer(markdown)) {
      if (token.type === 'heading' && (token as Tokens.Heading).depth <= 3 && groups.at(-1)!.length > 0) groups.push([])
      groups.at(-1)!.push(token)
    }
    return groups.flatMap((group) => section(group) ?? [])
  })
}

export interface Heading {
  level: number
  title: string
  section: number
}

/** R6: the level 1 and 2 headings, each the start of its section. */
export const contents = (sections: readonly Section[]): Heading[] =>
  sections.flatMap(({ level, title }, section) => (level === 1 || level === 2 ? [{ level, title, section }] : []))

export interface Match {
  section: number
  start: number
  length: number
}

/** R5: every match of `query` in reading order, ignoring case. */
export function findMatches(sections: readonly Section[], query: string): Match[] {
  const needle = query.toLowerCase()
  if (!needle) return []
  const matches: Match[] = []
  sections.forEach(({ plain }, section) => {
    const hay = plain.toLowerCase()
    for (let start = hay.indexOf(needle); start >= 0; start = hay.indexOf(needle, start + needle.length)) {
      matches.push({ section, start, length: needle.length })
    }
  })
  return matches
}
