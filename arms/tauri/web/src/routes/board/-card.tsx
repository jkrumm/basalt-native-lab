/**
 * One card of the board: basalt-ui's `KanbanCard`, whose menu and right-click menu carry Move to, Rename and the entries
 * here. Its title field is opened by `renaming` (the native menu, a double click) as well as by its own menu and F2.
 */
import { KanbanCard } from 'basalt-ui/cards'
import type { CheckedAction } from 'basalt-ui/core/action'
import { motion } from 'motion/react'
import type { ComponentProps } from 'react'
import { react } from '../../lab/port'
import { SPRING } from '../../lab/spring'
import { board } from './-board'
import { boardView, useBoardView } from './-store'

/** A card as `Board` takes it: a string id, with the core's own beside it. */
export type CardItem = { id: string; core: number; title: string; label: string; estimate: number | null }
type CardMove = Exclude<ComponentProps<typeof KanbanCard<string>>['move'], 'static'>

/** The estimate choices: none, then 0 to 13; the current one is ticked. */
function estimateChoices(card: CardItem): CheckedAction[] {
  const choose = (label: string, estimate: number | null): CheckedAction => ({
    id: `estimate-${label}`,
    label,
    checked: card.estimate === estimate,
    run: () => react(() => board.setEstimate(card.core, estimate)),
  })
  return [choose('None', null), ...Array.from({ length: 14 }, (_, n) => choose(String(n), n))]
}

export function CardView({ card, move }: { card: CardItem; move: CardMove }) {
  const editing = useBoardView((view) => view.editing === card.core)
  const selected = useBoardView((view) => view.selected === card.core)
  return (
    <div
      className="relative h-full p-0.5"
      data-selected={selected ? '' : undefined}
      onPointerDown={() => boardView.select(card.core)}
      onFocus={() => boardView.select(card.core)}
      onDoubleClick={(event) => {
        if (!(event.target as Element).closest('button, input, [role="menu"]')) boardView.edit(card.core)
      }}
      onInput={() => {
        // The keystroke in the title field: `lab.presented` follows the frame that shows it.
        if (editing) react(() => {})
      }}
      onDragStart={(event) => {
        // A drag inside the open field selects text; it must not lift the card.
        if (editing) event.preventDefault()
      }}
    >
      {selected ? (
        <motion.span
          aria-hidden
          initial={{ opacity: 0, scale: 0.96 }}
          animate={{ opacity: 1, scale: 1 }}
          transition={SPRING}
          className="absolute inset-0 rounded-inset bg-selected"
        />
      ) : null}
      <div className="relative h-full">
      <KanbanCard
        id={card.id}
        title={card.title}
        chips={[
          { label: card.label },
          { label: card.estimate === null ? 'Estimate' : `${card.estimate} pt`, choices: { label: 'Estimate', items: estimateChoices(card) } },
        ]}
        move={move}
        renaming={editing}
        onRenamingChange={(renaming) => boardView.edit(renaming ? card.core : null)}
        onRename={(title) => react(() => board.run({ op: 'rename', id: card.core, title }))}
        menu={[
          { id: 'duplicate', label: 'Duplicate', run: () => react(() => board.run({ op: 'duplicate', id: card.core })) },
          {
            id: 'delete',
            label: 'Delete',
            destructive: true,
            run: () => react(() => board.deleteCard(card.core)),
          },
        ]}
      />
      </div>
    </div>
  )
}
