// R3: the core's daily points as a line in a box. Pure, so it is tested without the app.
export interface Day {
  date: string
  value: number
}

export interface Box {
  width: number
  height: number
}

export function scale(days: readonly Day[], box: Box) {
  const values = days.map((day) => day.value)
  const low = Math.min(...values)
  const high = Math.max(...values)
  const x = (index: number) => (index / Math.max(days.length - 1, 1)) * box.width
  const y = (value: number) => box.height - ((value - low) / (high - low || 1)) * box.height
  return { low, high, x, y }
}

export function linePath(days: readonly Day[], box: Box): string {
  const { x, y } = scale(days, box)
  return days.map((day, i) => `${i ? 'L' : 'M'}${x(i).toFixed(1)} ${y(day.value).toFixed(1)}`).join(' ')
}

/** The day under a finger at `at` points from the plot's left edge. */
export function dayAt(at: number, width: number, count: number): number {
  return Math.min(count - 1, Math.max(0, Math.round((at / width) * (count - 1))))
}

/** The index of each month's first day, with its short name. */
export function months(days: readonly Day[]): { index: number; label: string }[] {
  const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
  return days.flatMap((day, index) => (day.date.endsWith('-01') ? [{ index, label: names[Number(day.date.slice(5, 7)) - 1]! }] : []))
}
