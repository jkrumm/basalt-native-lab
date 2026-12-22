/**
 * The board's changes, for the screen, the card menus and the native menu alike. Nothing is applied here: the port's
 * answer replaces the query's data.
 */
import type { QueryClient } from '@tanstack/react-query'
import { boardQuery } from '../../queries/board'
import { type BoardPort, type Columns, type Op, stepOp } from './-model'
import { boardView } from './-store'

export function createController(client: QueryClient, port: BoardPort) {
  const columns = (): Columns => client.getQueryData(boardQuery.queryKey) ?? []

  const run = async (op: Op): Promise<void> => {
    client.setQueryData(boardQuery.queryKey, await port(op))
  }

  const onSelected = async (change: (id: number) => Promise<void> | void): Promise<void> => {
    const id = boardView.get().selected
    if (id !== null) await change(id)
  }

  const step = (by: -1 | 1) =>
    onSelected(async (id) => {
      const op = stepOp(columns(), id, by)
      if (!op) return
      await run(op)
      boardView.reveal(id)
    })

  return {
    columns,
    run,
    moveUp: () => step(-1),
    moveDown: () => step(1),
    rename: () => onSelected((id) => boardView.edit(id)),
    duplicate: () => onSelected((id) => run({ op: 'duplicate', id })),
    delete: () =>
      onSelected(async (id) => {
        boardView.select(null)
        await run({ op: 'delete', id })
      }),
    undo: () => run({ op: 'undo' }),
    redo: () => run({ op: 'redo' }),
  }
}
