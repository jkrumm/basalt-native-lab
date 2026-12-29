// P1 and P3 to P5 without a view: the grid's arithmetic and what the Photos screens share. No native import at run time,
// so bun tests it.
import type { LabPhoto } from 'app-labnative'

export const CELL_MINIMUM = 96
export const GAP = 2
/** `lab.ready` waits for this many thumbnails on screen. */
export const READY_COUNT = 20
export const STRIP_SIDE = 48
export const STRIP_PITCH = STRIP_SIDE + 4

/** As many cells of at least the minimum as fit the width. */
export function columnCount(width: number): number {
  return Math.max(1, Math.floor((width + GAP) / (CELL_MINIMUM + GAP)))
}

export function cellSide(width: number, columns: number): number {
  return (width - GAP * (columns - 1)) / columns
}

export interface Row {
  key: string
  photos: readonly LabPhoto[]
}

/** The list's rows, one row of cells each; the native list builds only those on screen. */
export function rows(photos: readonly LabPhoto[], columns: number): Row[] {
  const all: Row[] = []
  for (let start = 0; start < photos.length; start += columns) {
    all.push({ key: photos[start]!.id, photos: photos.slice(start, start + columns) })
  }
  return all
}

const clamp = (index: number, count: number) => Math.min(Math.max(index, 0), count - 1)

/** P3: a drag along the strip pulls later photos in when it goes left, one a pitch. */
export function scrubIndex(start: number, dragged: number, count: number): number {
  return clamp(start - Math.trunc(dragged / STRIP_PITCH), count)
}

/** P3: the photo under a tap on the strip, whose current photo sits in the middle. */
export function tappedIndex(current: number, x: number, width: number, count: number): number {
  return clamp(current + Math.round((x - width / 2) / STRIP_PITCH), count)
}

/** P4: a third of the page or a flick turns it; 0 lets it spring back, as at either end. */
export function swipeStep(dragged: number, velocity: number, width: number, index: number, count: number): -1 | 0 | 1 {
  const flick = Math.abs(velocity) > 500 && Math.sign(velocity) === Math.sign(dragged)
  if (dragged === 0 || (!flick && Math.abs(dragged) < width / 3)) return 0
  const step = dragged < 0 ? 1 : -1
  return index + step < 0 || index + step >= count ? 0 : step
}

export function matching(photos: readonly LabPhoto[], query: string): readonly LabPhoto[] {
  if (query === '') return photos
  const wanted = query.toLocaleLowerCase('en-US')
  const holds = (text: string) => text.toLocaleLowerCase('en-US').includes(wanted)
  return photos.filter((photo) => holds(photo.title) || holds(photo.author))
}

/** Web links only: the manifest is data, and a tap must not open a file or another app. */
export function webLink(address: string | undefined): string | undefined {
  return address && /^https?:\/\//i.test(address) ? address : undefined
}

/** The catalogue, what the search leaves of it, the selection and the photo on show. */
export class PhotoStore {
  visible: readonly LabPhoto[] = []
  loaded = false
  failure: string | undefined
  /** P5: a tap toggles a photo instead of opening it. */
  selecting = false
  selection: ReadonlySet<string> = new Set()
  /** The photo the viewer and the info sheet are about. */
  current: string | undefined

  private all: readonly LabPhoto[] = []
  private positions = new Map<string, number>()
  private query = ''
  private readonly listeners = new Set<() => void>()

  subscribe = (listener: () => void) => {
    this.listeners.add(listener)
    return () => void this.listeners.delete(listener)
  }

  show(photos: readonly LabPhoto[]) {
    this.all = photos
    this.loaded = true
    this.apply()
  }

  fail(reason: string) {
    this.failure = reason
    this.changed()
  }

  filter(query: string) {
    if (query === this.query) return
    this.query = query
    this.apply()
  }

  position(id: string): number | undefined {
    return this.positions.get(id)
  }

  photo(id: string | undefined): LabPhoto | undefined {
    const at = id === undefined ? undefined : this.positions.get(id)
    return at === undefined ? undefined : this.visible[at]
  }

  /** A tap on a cell: true when it opens the viewer, false when select mode took it. */
  tap(id: string): boolean {
    if (this.selecting) {
      const next = new Set(this.selection)
      if (!next.delete(id)) next.add(id)
      this.selection = next
    } else {
      this.current = id
    }
    this.changed()
    return !this.selecting
  }

  view(id: string) {
    if (id === this.current) return
    this.current = id
    this.changed()
  }

  toggleSelecting() {
    this.selecting = !this.selecting
    this.selection = new Set()
    this.changed()
  }

  private apply() {
    this.visible = matching(this.all, this.query)
    this.positions = new Map(this.visible.map((photo, index) => [photo.id, index]))
    this.selection = new Set([...this.selection].filter((id) => this.positions.has(id)))
    if (this.current !== undefined && !this.positions.has(this.current)) this.current = undefined
    this.changed()
  }

  private changed() {
    this.listeners.forEach((listener) => listener())
  }
}
