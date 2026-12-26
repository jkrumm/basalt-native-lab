/**
 * One card of the board: basalt-ui's `KanbanCard`, whose menu and right-click menu carry Move to, Rename and the entries
 * here. Its title field is opened by `renaming` (the native menu, a double click) as well as by its own menu and F2.
 */
import { KanbanCard } from 'basalt-ui/cards'
import type { Action, CheckedAction } from 'basalt-ui/core/action'
import { Badge } from 'basalt-ui/ui/badge'
import { motion } from 'motion/react'
import type { ComponentProps } from 'react'
import { actionLabel, allowed, CARD_ACTIONS, type CardPlace } from '../../lab/actions'
import { run } from '../../lab/commands'
import { react } from '../../lab/port'
import { shortDay, today } from '../../lib/day'
import { SPRING } from '../../lab/spring'
import { board } from './-board'
import { boardView, useBoardView } from './-store'

/** A card as `Board` takes it: a string id, with the core's own beside it. */
export type CardItem = { id: string; core: number; title: string; label: string; estimate: number | null; due?: string | null }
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

/**
 * The card's menu entries, one per declared card action (rename is the card's own, and "Move to" its own too). Running
 * one acts on this card: the pointer that opened the menu has selected it.
 */
export function cardEntries(card: CardItem, place: CardPlace | null, sorted: boolean): Action[] {
  const at = { onBoard: true, busy: false, sorted, card: place }
  return CARD_ACTIONS.filter((action) => action.id !== 'board.rename').map((action) => ({
    id: action.id,
    label: actionLabel(action.id, action.id === 'board.sort-estimate' && sorted),
    enabled: () => allowed(action, at),
    ...(action.id === 'board.delete' ? { destructive: true } : {}),
    run: () => {
      boardView.select(card.core)
      run(action.id)
    },
  }))
}

export function CardView({ card, move, place = null }: { card: CardItem; move: CardMove; place?: CardPlace | null }) {
  const sorted = useBoardView((view) => view.sortByEstimate)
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
        // The card's own up and down are off: the declared moves are in `menu`, with their own condition.
        move={typeof move === 'string' ? move : { ...move, sorted: true }}
        renaming={editing}
        onRenamingChange={(renaming) => boardView.edit(renaming ? card.core : null)}
        onRename={(title) => react(() => board.run({ op: 'rename', id: card.core, title }))}
        menu={cardEntries(card, place, sorted)}
      />
      </div>
      {card.due ? (
        <Badge tone={card.due < today() ? 'bad' : 'neutral'} className="pointer-events-none absolute right-3 bottom-3">
          {shortDay(card.due)}
        </Badge>
      ) : null}
    </div>
  )
}
