/** The board: basalt-ui's `Board` over the core's four columns, windowed, with drag. */
import { useQuery } from '@tanstack/react-query'
import { ArrowDownUp } from 'lucide-react'
import { actionLabel } from '../../lab/actions'
import { run } from '../../lab/commands'
import { Board } from 'basalt-ui/cards'
import { EmptyState, Page, PageBar } from 'basalt-ui/page'
import { drag } from 'basalt-ui/ui/sortable-list'
import { VirtualList } from 'basalt-ui/ui/virtual-list'
import { useEffect } from 'react'
import { react, useLabReady } from '../../lab/port'
import { boardQuery } from '../../queries/board'
import { board } from './-board'
import { CardView, type CardItem } from './-card'
import { CardDialog } from './-dialogs'
import { type Columns, cardPlace, sortByEstimate } from './-model'
import { boardView, useBoardView } from './-store'

/** The height of a card: a title of two lines and its label. */
const CARD_HEIGHT = 92

function Cards({ columns: core }: { columns: Columns }) {
  useLabReady('board')
  const sorted = useBoardView((view) => view.sortByEstimate)
  // C1: every column's menu holds the one board-wide sort, as `Board`'s `sorted` orders every column.
  const sortItem = {
    id: 'sort-estimate',
    label: actionLabel('board.sort-estimate', sorted),
    icon: ArrowDownUp,
    run: () => run('board.sort-estimate'),
  }
  const columns = sorted ? sortByEstimate(core) : core
  const reveal = useBoardView((view) => view.reveal)
  // A reveal made before the screen mounts (a palette pick from another route) scrolls on arrival; it is dropped at
  // unmount, so returning to the screen does not scroll again.
  useEffect(() => boardView.clearReveal, [])
  const lanes = columns.map((column) => ({ id: String(column.id), label: column.title, menu: [sortItem] }))
  // `Board` and `KanbanCard` name cards by string.
  const items: Record<string, CardItem[]> = Object.fromEntries(
    columns.map((column) => [String(column.id), column.cards.map((card) => ({ ...card, id: String(card.id), core: card.id }))]),
  )
  return (
    <Board
      label="Board"
      columns={lanes}
      items={items}
      drag={drag}
      sorted={sorted}
      reveal={reveal}
      virtual={{ list: VirtualList, cardHeight: CARD_HEIGHT }}
      onMove={(move) =>
        react(() => board.run({ op: 'move', id: Number(move.id), column: Number(move.to), position: move.index }))
      }
      card={(card, move) => <CardView key={card.id} card={card} move={move} place={cardPlace(columns, card.core)} />}
    />
  )
}

export function BoardScreen() {
  const query = useQuery(boardQuery)
  return (
    <Page>
      <PageBar title="Board" />
      {query.data ? (
        <Cards columns={query.data} />
      ) : (
        query.isError && <EmptyState title="No board" cause={query.error.message} />
      )}
      {query.data ? <CardDialog columns={query.data} /> : null}
    </Page>
  )
}
