/** The board: basalt-ui's `Board` over the core's four columns, windowed, with drag. */
import { useQuery } from '@tanstack/react-query'
import { ArrowDownUp } from 'lucide-react'
import { Board } from 'basalt-ui/cards'
import { EmptyState, Page, PageBar } from 'basalt-ui/page'
import { drag } from 'basalt-ui/ui/sortable-list'
import { VirtualList } from 'basalt-ui/ui/virtual-list'
import { useEffect, useEffectEvent, useRef } from 'react'
import { react, useLabReady } from '../../lab/port'
import { boardQuery } from '../../queries/board'
import { board } from './-board'
import { CardView, type CardItem } from './-card'
import { type Columns, placeOf, sortByEstimate } from './-model'
import { boardView, useBoardView } from './-store'

/** The height of a card: a title of two lines and its label. */
const CARD_HEIGHT = 92
/** A virtual row: the card and `Board`'s gap under it. */
const ROW = CARD_HEIGHT + 10

/** Scrolls the column that holds the card to it: a windowed card is not in the tree until then. */
function useReveal(columns: Columns) {
  const reveal = useBoardView((view) => view.reveal)
  // A reveal made before the screen mounts (a palette pick from another route) scrolls on arrival; the Board clears
  // the reveal it has scrolled to at unmount, so returning to it does not scroll again.
  const handled = useRef<number | undefined>(undefined)
  const scroll = useEffectEvent((id: number) => {
    const place = placeOf(columns, id)
    if (!place) return
    const region = document.querySelector(`[role="region"][aria-label="${CSS.escape(place.column.title)}"]`)
    if (!region) return
    const top = place.index * ROW
    if (top >= region.scrollTop && top + ROW <= region.scrollTop + region.clientHeight) return
    region.scrollTop = top - (region.clientHeight - ROW) / 2
  })
  useEffect(() => {
    if (!reveal || reveal.nth === handled.current) return
    handled.current = reveal.nth
    scroll(reveal.id)
  }, [reveal])
  useEffect(() => boardView.clearReveal, [])
}

function Cards({ columns: core }: { columns: Columns }) {
  useLabReady('board')
  const sorted = useBoardView((view) => view.sortByEstimate)
  const columns = sorted ? sortByEstimate(core) : core
  useReveal(columns)
  const lanes = columns.map((column) => ({ id: String(column.id), label: column.title }))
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
      virtual={{ list: VirtualList, cardHeight: CARD_HEIGHT }}
      onMove={(move) =>
        react(() => board.run({ op: 'move', id: Number(move.id), column: Number(move.to), position: move.index }))
      }
      card={(card, move) => <CardView key={card.id} card={card} move={move} />}
    />
  )
}

export function BoardScreen() {
  const query = useQuery(boardQuery)
  const sorted = useBoardView((view) => view.sortByEstimate)
  return (
    <Page>
      <PageBar
        title="Board"
        actions={[
          {
            id: 'sort-estimate',
            label: sorted ? 'Stop sorting by estimate' : 'Sort by estimate',
            icon: ArrowDownUp,
            onClick: () => boardView.toggleSort(),
          },
        ]}
      />
      {query.data ? (
        <Cards columns={query.data} />
      ) : (
        query.isError && <EmptyState title="No board" cause={query.error.message} />
      )}
    </Page>
  )
}
