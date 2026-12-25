/**
 * SPEC P1: the grid. One row of the `VirtualList` is one line of equal squares; the column count follows the
 * measured width, so only the lines near the viewport are in the DOM.
 */
import { vars } from 'basalt-ui/core/cn'
import { VirtualList } from 'basalt-ui/ui/virtual-list'
import { useEffect, useRef, useState, type RefObject, type SyntheticEvent } from 'react'
import { motion } from 'motion/react'
import { thumbEdge, thumbSrc } from '../../lab/image'
import { invoke } from '../../lab/native'
import { SPRING } from '../../lab/spring'
import { FlightCell, thumbs } from './-flight'

/** The narrowest a cell gets and the space between cells, in CSS px. */
const CELL_MIN = 140
const GAP = 4
/** The width the first render assumes, before the element is measured. */
const INITIAL_WIDTH = 1000
/** `lab.ready` waits for this many decoded thumbnails. */
const READY_AFTER = 20

export function layoutFor(width: number): { columns: number; row: number } {
  const columns = Math.max(1, Math.floor((width + GAP) / (CELL_MIN + GAP)))
  const cell = (width - GAP * (columns - 1)) / columns
  return { columns, row: cell + GAP }
}

/** The cells, as indices `[from, to)`, that the list shows: its rows in view, not the overscan around them. */
export function visibleRange(
  list: { scrollTop: number; clientHeight: number },
  row: number,
  columns: number,
): { from: number; to: number } {
  return {
    from: Math.floor(list.scrollTop / row) * columns,
    to: Math.ceil((list.scrollTop + list.clientHeight) / row) * columns,
  }
}

/**
 * Tells Rust which thumbnails of this size still have a cell, and which of those are on screen: it drops the queued
 * requests of the cells that left and serves the ones in view first.
 */
function useThumbWindow(
  host: RefObject<HTMLDivElement | null>,
  ids: readonly string[],
  layout: { px: number; row: number; columns: number },
) {
  const { px, row, columns } = layout
  useEffect(() => {
    const element = host.current
    if (!element) return
    let frame = 0
    const report = () => {
      frame = 0
      const list = element.firstElementChild
      if (!list) return
      const { from, to } = visibleRange(list, row, columns)
      const mounted: string[] = []
      const visible: string[] = []
      for (const cell of element.querySelectorAll<HTMLElement>('img[data-index]')) {
        const index = Number(cell.dataset['index'])
        const id = ids[index]
        if (id === undefined) continue
        mounted.push(id)
        if (index >= from && index < to) visible.push(id)
      }
      void invoke('lab_thumb_window', { edge: px, mounted, visible }).catch(() => undefined)
    }
    const schedule = () => {
      frame ||= requestAnimationFrame(report)
    }
    const observer = new MutationObserver(schedule)
    observer.observe(element, { childList: true, subtree: true })
    schedule()
    return () => {
      observer.disconnect()
      cancelAnimationFrame(frame)
    }
  }, [host, ids, px, row, columns])
}

export type Modifiers = { shift: boolean; toggle: boolean }

export type PhotoGridProps = {
  ids: readonly string[]
  selected: ReadonlySet<string>
  /** The photo last acted on; Enter opens it. */
  cursor: number | null
  /** A photo to scroll into view when it changes. */
  reveal: number | null
  onPick: (index: number, modifiers: Modifiers) => void
  onOpen: (index: number) => void
  /** Up or Down: the cursor moves by one row of cells. */
  onStep: (by: number) => void
  onReady: () => void
}

/** The width of the list's content box, scrollbar gutter excluded. */
function useListWidth() {
  const host = useRef<HTMLDivElement>(null)
  const [width, setWidth] = useState(INITIAL_WIDTH)
  useEffect(() => {
    const element = host.current
    if (!element) return
    const measure = () => {
      const list = element.firstElementChild
      if (list && list.clientWidth > 0) setWidth(list.clientWidth)
    }
    measure()
    const observer = new ResizeObserver(measure)
    observer.observe(element)
    return () => observer.disconnect()
  }, [])
  return { host, width }
}

function indexOf(event: { target: EventTarget }): number | null {
  const cell = (event.target as HTMLElement).dataset['index']
  return cell === undefined ? null : Number(cell)
}

export function PhotoGrid({ ids, selected, cursor, reveal, onPick, onOpen, onStep, onReady }: PhotoGridProps) {
  const { host, width } = useListWidth()
  const { columns, row } = layoutFor(width)
  const px = thumbEdge(row - GAP)
  const rows = Math.ceil(ids.length / columns)
  const decoded = useRef(0)
  // The ring springs in when a photo becomes selected, not when a selected one scrolls back into view.
  const settled = useRef(selected)
  useEffect(() => {
    settled.current = selected
  }, [selected])

  useThumbWindow(host, ids, { px, row, columns })
  // Cells of a size that is gone, or the whole grid with it, are waited for by nobody.
  useEffect(
    () => () => void invoke('lab_thumb_window', { edge: px, mounted: [], visible: [] }).catch(() => undefined),
    [px],
  )

  // A request Rust dropped answers with an error: a cell that is still here asks once more.
  const onError = (event: SyntheticEvent<HTMLImageElement>) => {
    const image = event.currentTarget
    if (!image.isConnected || image.dataset['retried'] !== undefined) return
    image.dataset['retried'] = ''
    // Setting the same address again loads it again.
    image.setAttribute('src', image.getAttribute('src') ?? '')
  }

  const onLoad = (event: SyntheticEvent<HTMLImageElement>) => {
    const { dataset, naturalWidth, naturalHeight, src } = event.currentTarget
    const loaded = ids[Number(dataset['index'])]
    if (loaded !== undefined && naturalHeight > 0) thumbs.set(loaded, { src, aspect: naturalWidth / naturalHeight })
    if (decoded.current >= READY_AFTER) return
    const list = host.current?.firstElementChild
    if (!list) return
    // Only cells on screen count; a small window holds fewer than the twenty.
    const { from, to } = visibleRange(list, row, columns)
    const index = Number(dataset['index'])
    if (index < from || index >= to) return
    const wanted = Math.min(READY_AFTER, ids.length, to - from)
    const count = () => {
      decoded.current += 1
      if (decoded.current === wanted) onReady()
    }
    void event.currentTarget.decode().then(count, () => undefined)
  }

  return (
    <div ref={host} className="flex min-h-0 flex-1 flex-col">
      <VirtualList
        className="flex-1 select-none"
        // oxlint-disable-next-line jsx-a11y/prefer-tag-over-role -- a grid of pictures: no HTML element is one
        role="listbox"
        tabIndex={0}
        // The cells are plain images (one node each), so the list takes their clicks.
        onClick={(event) => {
          const index = indexOf(event)
          if (index !== null) onPick(index, { shift: event.shiftKey, toggle: event.metaKey })
        }}
        onDoubleClick={(event) => {
          const index = indexOf(event)
          if (index !== null) onOpen(index)
        }}
        onKeyDown={(event) => {
          if (event.key === 'Enter' && cursor !== null) onOpen(cursor)
          if (event.key === 'ArrowUp' || event.key === 'ArrowDown') {
            // The arrows move the cursor, not the scroll; the list follows the cursor.
            event.preventDefault()
            onStep(event.key === 'ArrowUp' ? -columns : columns)
          }
        }}
        aria-label="Photos"
        aria-multiselectable
        count={rows}
        estimateSize={() => row}
        // A new identity each render: the virtualizer then re-reads the row heights after a width change.
        getItemKey={(index) => ids[index * columns] ?? index}
        revealIndex={reveal === null ? undefined : Math.floor(reveal / columns)}
        overscan={3}
      >
        {([item]) => {
          if (!item) return null
          const start = item.index * columns
          return (
            <div
              className="grid grid-cols-[repeat(var(--columns),minmax(0,1fr))] gap-1 pb-1"
              style={vars({ '--columns': String(columns) })}
            >
              {ids.slice(start, start + columns).map((id, offset) => (
                <img
                  key={id}
                  // oxlint-disable-next-line jsx-a11y/no-noninteractive-element-to-interactive-role, jsx-a11y/prefer-tag-over-role -- an option that is a picture
                  role="option"
                  aria-selected={selected.has(id)}
                  alt={`Number ${start + offset + 1}`}
                  data-index={start + offset}
                  src={thumbSrc(id, px)}
                  decoding="async"
                  draggable={false}
                  onLoad={onLoad}
                  onError={onError}
                  className="col-start-(--column) row-start-1 aspect-square w-full object-cover"
                  style={vars({ '--column': String(offset + 1) })}
                />
              ))}
              {ids.slice(start, start + columns).map((id, offset) =>
                selected.has(id) ? (
                  <motion.span
                    key={`ring-${id}`}
                    aria-hidden
                    initial={settled.current.has(id) ? false : { opacity: 0, scale: 1.08 }}
                    animate={{ opacity: 1, scale: 1 }}
                    transition={SPRING}
                    className="pointer-events-none col-start-(--column) row-start-1 outline-3 -outline-offset-3 outline-primary"
                    style={vars({ '--column': String(offset + 1) })}
                  />
                ) : null,
              )}
              {cursor !== null && cursor >= start && cursor < start + columns && ids[cursor] !== undefined ? (
                <FlightCell
                  key={ids[cursor]}
                  id={ids[cursor]}
                  src={thumbSrc(ids[cursor], px)}
                  column={cursor - start}
                />
              ) : null}
            </div>
          )
        }}
      </VirtualList>
    </div>
  )
}
