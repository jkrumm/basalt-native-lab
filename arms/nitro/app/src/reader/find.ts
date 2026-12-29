// R5: the query, its matches and the one on show. The rows read it, so a step repaints the mounted rows alone.
import type { Match } from './document'

export interface Find {
  query: string
  matches: readonly Match[]
  current: number
  /** Counts the finds and steps: a step onto the only hit changes nothing else, and still has to move to it. */
  jump: number
}

let find: Find = { query: '', matches: [], current: 0, jump: 0 }
const listeners = new Set<() => void>()

export const getFind = () => find

export const subscribeFind = (listener: () => void) => {
  listeners.add(listener)
  return () => void listeners.delete(listener)
}

export function setFind(next: Omit<Find, 'jump'>) {
  find = { ...next, jump: find.jump + 1 }
  listeners.forEach((listener) => listener())
}

/** The row's marks (start and length pairs), which of them is the current match (-1 for none) and that row's jump. */
export function marksOf({ matches, current, jump }: Find, section: number): { marks: number[]; current: number; jump: number } {
  const marks: number[] = []
  let on = -1
  matches.forEach((match, index) => {
    if (match.section !== section) return
    if (index === current) on = marks.length / 2
    marks.push(match.start, match.length)
  })
  return { marks, current: on, jump: on < 0 ? 0 : jump }
}
