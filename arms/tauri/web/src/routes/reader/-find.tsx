/**
 * SPEC R5: the find bar. Matches are painted with the CSS Custom Highlight API (`::highlight` in index.css), so the
 * document is not rewritten. Nothing is searched while an IME composes; the commit searches.
 */
import { ControlHome } from 'basalt-ui/controls'
import { Button } from 'basalt-ui/ui/button'
import { Input } from 'basalt-ui/ui/input'
import { ChevronDown, ChevronUp, X } from 'lucide-react'
import { useEffect, useRef, useState, type RefObject } from 'react'
import { react } from '../../lab/port'
import { findRanges } from './-matches'

const ALL = 'reader-find'
const CURRENT = 'reader-find-current'

/** A later highlight paints over an earlier one of the same priority. */
function paint(ranges: Range[], current: number): void {
  CSS.highlights.set(ALL, new Highlight(...ranges))
  const at = ranges[current]
  CSS.highlights.set(CURRENT, new Highlight(...(at ? [at] : [])))
  at?.startContainer.parentElement?.scrollIntoView({ block: 'center' })
}

function clear(): void {
  CSS.highlights.delete(ALL)
  CSS.highlights.delete(CURRENT)
}

type Props = {
  containerRef: RefObject<HTMLDivElement | null>
  /** Grows with every find command: the input takes the focus again. */
  focusRequest: number
  onClose: () => void
}

export function FindBar({ containerRef, focusRequest, onClose }: Props) {
  const input = useRef<HTMLInputElement>(null)
  const ranges = useRef<Range[]>([])
  const composing = useRef(false)
  const [query, setQuery] = useState('')
  const [hits, setHits] = useState({ count: 0, at: 0 })

  useEffect(() => {
    input.current?.focus()
    input.current?.select()
  }, [focusRequest])
  useEffect(() => clear, [])

  const show = (at: number) => {
    paint(ranges.current, at)
    setHits({ count: ranges.current.length, at })
  }
  const search = (value: string) =>
    react(() => {
      ranges.current = containerRef.current ? findRanges(containerRef.current, value) : []
      show(0)
    })
  const step = (by: number) => {
    const { length } = ranges.current
    if (length > 0) react(() => show((hits.at + by + length) % length))
  }

  return (
    <div className="sticky top-(--basalt-page-sticky-top) z-sticky flex items-center gap-2 bg-background py-2">
      <ControlHome home="command">
        <Input
        ref={input}
        aria-label="Find in document"
        placeholder="Find in document"
        autoComplete="off"
        value={query}
        onChange={(event) => {
          setQuery(event.target.value)
          if (!composing.current) search(event.target.value)
        }}
        onCompositionStart={() => {
          composing.current = true
        }}
        onCompositionEnd={(event) => {
          composing.current = false
          search(event.currentTarget.value)
        }}
        onKeyDown={(event) => {
          // Safari ends the composition before the confirming Enter and names that key 229.
          if (event.nativeEvent.isComposing || event.keyCode === 229) return
          if (event.key === 'Enter') step(event.shiftKey ? -1 : 1)
          if (event.key === 'Escape') react(onClose)
        }}
      />
      </ControlHome>
      <output className="shrink-0 text-sm text-muted-foreground tabular-nums">
        {hits.count === 0 ? (query === '' ? '' : 'No matches') : `${hits.at + 1} of ${hits.count}`}
      </output>
      <Button variant="ghost" shape="icon" aria-label="Previous match" onClick={() => step(-1)}>
        <ChevronUp />
      </Button>
      <Button variant="ghost" shape="icon" aria-label="Next match" onClick={() => step(1)}>
        <ChevronDown />
      </Button>
      <Button variant="ghost" shape="icon" aria-label="Close find" onClick={() => react(onClose)}>
        <X />
      </Button>
    </div>
  )
}
