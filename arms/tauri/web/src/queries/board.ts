/** The board's one query. It is stale never: only a change the page asks for alters the board, and it answers. */
import { queryOptions } from '@tanstack/react-query'
import { invoke } from '../lab/native'
import type { BoardPort, Columns } from '../routes/board/-model'

export const boardPort: BoardPort = (op) => invoke<Columns>('lab_board', { op: op ?? null })

export const boardQuery = queryOptions({
  queryKey: ['board'],
  queryFn: () => boardPort(),
  staleTime: Number.POSITIVE_INFINITY,
})
