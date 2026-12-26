import { createFormat } from 'basalt-ui/core/format'

/** Calendar days as the core holds them: `YYYY-MM-DD`, in local time, never a moment. */
const two = (n: number) => String(n).padStart(2, '0')

export function dayOf(date: Date): string {
  return `${date.getFullYear()}-${two(date.getMonth() + 1)}-${two(date.getDate())}`
}

export const today = (): string => dayOf(new Date())

export function addDays(day: string, days: number): string {
  const [y, m, d] = day.split('-').map(Number)
  return dayOf(new Date(y!, m! - 1, d! + days))
}

const SHORT = createFormat({ locale: 'en-GB', timeZone: 'host' })

/** `5 Jan`: the badge's day and short month. */
export function shortDay(day: string): string {
  const [y, m, d] = day.split('-').map(Number)
  return SHORT.date(new Date(y!, m! - 1, d!), 'day')
}
