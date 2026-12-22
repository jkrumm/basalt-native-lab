/**
 * SPEC R1, R2 and R4: the chapters as one scrolling column, one section each. A section skips its layout while it is
 * off screen (`content-visibility`), its text stays in the tree for find and selection. The corpus is untrusted
 * Markdown; CodeBlock highlights its Rust fences.
 */
import { Markdown } from 'basalt-ui/content'
import { headingSlug, SlugTracker } from 'basalt-ui/core/slug'
import { Prose } from 'basalt-ui/page'
import { memo, useEffect, useState, startTransition, type RefObject } from 'react'
import { afterPresent } from '../../lab/port'
import type { Chapter } from '../../queries/reader'

type MdNode = {
  type: string
  value?: string
  depth?: number
  lang?: string | null
  children?: MdNode[]
  data?: { hProperties?: Record<string, string> }
}

const textOf = (node: MdNode): string => node.value ?? node.children?.map(textOf).join('') ?? ''

/**
 * Heading ids unique over the whole column: each chapter is its own Markdown, and "Summary" closes most of them.
 * Headings go one level down (the page bar owns the `h1`, and prose styles from `h2`). The book's fences carry mdBook attributes (`rust,ignore`), cut here so the language is the one CodeBlock knows.
 */
function chapterPlugin(prefix: string) {
  return () => (tree: MdNode) => {
    const slugs = new SlugTracker()
    const walk = (node: MdNode) => {
      if (node.type === 'code' && node.lang) node.lang = node.lang.split(',')[0]!
      if (node.type === 'heading') {
        node.depth = Math.min(node.depth! + 1, 6)
        const id = `${prefix}-${slugs.slug(textOf(node)) || headingSlug(prefix)}`
        node.data = { ...node.data, hProperties: { ...node.data?.hProperties, id } }
      }
      node.children?.forEach(walk)
    }
    walk(tree)
  }
}

const Section = memo(function Section({ chapter, index }: { chapter: Chapter; index: number }) {
  const [plugins] = useState(() => [chapterPlugin(`c${index}`)])
  return (
    <section className="reader-chapter" data-chapter={chapter.file}>
      <Markdown contentTrust="untrusted" remarkPlugins={plugins}>
        {chapter.text}
      </Markdown>
    </section>
  )
})

type Props = {
  chapters: readonly Chapter[]
  containerRef: RefObject<HTMLDivElement | null>
  /** The first chapter is laid out and on screen. Keep it stable: a new one starts the render again. */
  onReady: () => void
}

/** The first chapter is rendered alone; the rest follow once it is presented. */
export function ReaderDocument({ chapters, containerRef, onReady }: Props) {
  const [all, setAll] = useState(false)
  useEffect(() => {
    afterPresent(() => {
      onReady()
      startTransition(() => setAll(true))
    })
  }, [onReady])
  return (
    <div ref={containerRef} className="reader-document">
      <Prose>
        {(all ? chapters : chapters.slice(0, 1)).map((chapter, index) => (
          <Section key={chapter.file} chapter={chapter} index={index} />
        ))}
      </Prose>
    </div>
  )
}
