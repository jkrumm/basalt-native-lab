/** The two reads of the Reader screen. The corpus is a fixed set of files. */
import { queryOptions } from '@tanstack/react-query'
import { invoke } from '../lab/native'

export type Chapter = { file: string; title: string; words: number; text: string }
export type SeriesRow = { date: string; value: number }
export type SeriesPoint = { day: Date; value: number }

/** The rows of `reader_series` as chart points: the ISO date as its UTC midnight. */
export function parseSeries(rows: readonly SeriesRow[]): SeriesPoint[] {
  return rows.map(({ date, value }) => {
    const day = new Date(`${date}T00:00:00Z`)
    if (Number.isNaN(day.getTime())) throw new Error(`series: not a date: ${date}`)
    return { day, value }
  })
}

export const readerChaptersQuery = queryOptions({
  queryKey: ['reader-chapters'],
  queryFn: () => invoke<Chapter[]>('reader_chapters'),
  staleTime: Number.POSITIVE_INFINITY,
  retry: false,
})

export const readerSeriesQuery = queryOptions({
  queryKey: ['reader-series'],
  queryFn: async () => parseSeries(await invoke<SeriesRow[]>('reader_series')),
  staleTime: Number.POSITIVE_INFINITY,
  retry: false,
})
