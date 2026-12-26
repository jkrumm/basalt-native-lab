/** What `allowed` is asked about: the screen, the board's view and the card the keys act on. */
import { boardQuery } from '../queries/board'
import { cardPlace } from '../routes/board/-model'
import { boardView } from '../routes/board/-store'
import type { Situation } from './actions'
import { queryClient } from './query'

export function situation(path: string = window.location.pathname): Situation {
  const view = boardView.get()
  const columns = queryClient.getQueryData(boardQuery.queryKey) ?? []
  return {
    onBoard: path === '/board',
    busy: view.editing !== null || view.dialog !== null,
    sorted: view.sortByEstimate,
    card: view.selected === null ? null : cardPlace(columns, view.selected),
  }
}
