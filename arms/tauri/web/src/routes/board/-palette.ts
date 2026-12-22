/** The palette's card rows: the best matches over every card title; picking one opens the board at it. */
import type { PaletteGroup } from 'basalt-ui/shell'
import { react } from '../../lab/port'
import { type Columns, searchCards } from './-model'
import { boardView } from './-store'

export function cardGroups(columns: Columns, query: string, open: () => void): readonly PaletteGroup[] {
  return [
    {
      label: 'Cards',
      rows: searchCards(columns, query).map(({ card, column }) => ({
        id: String(card.id),
        title: card.title,
        detail: column.title,
        kind: 'Card',
        run: () =>
          react(() => {
            open()
            boardView.reveal(card.id)
          }),
      })),
    },
  ]
}
