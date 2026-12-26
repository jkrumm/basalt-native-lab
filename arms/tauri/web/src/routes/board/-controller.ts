/**
 * The board's changes, for the screen, the card menus and the native menu alike. Nothing is applied here: the port's
 * answer replaces the query's data.
 */
import type { QueryClient } from '@tanstack/react-query'
import { notify } from 'basalt-ui'
import { boardQuery } from '../../queries/board'
import { type BoardPort, type Columns, type Op, columnOp, placeOf, stepOp } from './-model'
import { boardView } from './-store'

export function createController(client: QueryClient, port: BoardPort) {
  const columns = (): Columns => client.getQueryData(boardQuery.queryKey) ?? []

  const send = async (op: Op): Promise<void> => {
    client.setQueryData(boardQuery.queryKey, await port(op))
  }

  // One change at a time: a change that depends on the board (a step) reads it after the change before it answered.
  let last: Promise<void> = Promise.resolve()
  // A change can take the selected card away (a delete, an undo of its duplicate): the keys then act on no card.
  const keepSelectionOnBoard = (): void => {
    const selected = boardView.get().selected
    if (selected !== null && !placeOf(columns(), selected)) boardView.select(null)
  }
  const queue = (change: () => Promise<void>): Promise<void> => {
    // A refused change (its card is gone) is said, and the changes after it still run.
    last = last.then(change).then(keepSelectionOnBoard).catch((error: unknown) => {
      notify('error', { title: 'Board change failed', message: String(error), key: 'board' })
    })
    return last
  }

  const run = (op: Op): Promise<void> => queue(() => send(op))

  const deleteCard = (id: number): Promise<void> => {
    if (boardView.get().selected === id) boardView.select(null)
    return run({ op: 'delete', id })
  }

  const onSelected = async (change: (id: number) => Promise<void> | void): Promise<void> => {
    const id = boardView.get().selected
    if (id !== null) await change(id)
  }

  // The sorted view shows the core's order by estimate, so a step (which moves by the core's order) would not match it.
  const step = (by: -1 | 1) =>
    onSelected((id) =>
      queue(async () => {
        if (boardView.get().sortByEstimate) return
        const op = stepOp(columns(), id, by)
        if (!op) return
        await send(op)
        boardView.reveal(id)
      }),
    )

  // The column is the core's, so a move to another one is true in the sorted view too.
  const moveColumn = (by: -1 | 1) =>
    onSelected((id) =>
      queue(async () => {
        const op = columnOp(columns(), id, by)
        if (!op) return
        await send(op)
        boardView.reveal(id)
      }),
    )

  return {
    columns,
    moveLeft: () => moveColumn(-1),
    moveRight: () => moveColumn(1),
    run,
    moveUp: () => step(-1),
    moveDown: () => step(1),
    rename: () => onSelected((id) => boardView.edit(id)),
    setEstimate: (id: number, estimate: number | null) => run({ op: 'setEstimate', id, estimate }),
    setDue: (id: number, due: string | null) => run({ op: 'setDue', id, due }),
    askDue: () => onSelected((id) => boardView.ask('due', id)),
    askEstimate: () => onSelected((id) => boardView.ask('estimate', id)),
    duplicate: () => onSelected((id) => run({ op: 'duplicate', id })),
    delete: () => onSelected(deleteCard),
    deleteCard,
    undo: () => run({ op: 'undo' }),
    redo: () => run({ op: 'redo' }),
  }
}
