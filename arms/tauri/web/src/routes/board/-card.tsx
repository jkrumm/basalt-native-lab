/**
 * One card of the board. At rest it is basalt-ui's `KanbanCard`, whose menu and right-click menu carry Move to and the
 * entries here. The card being renamed is a `Card` holding an `Input`, not `KanbanCard`'s `onRename`: the native menu's
 * Rename and a double click open the field from outside the card, and `onRename` starts only from its own menu and F2.
 */
import { KanbanCard } from 'basalt-ui/cards'
import type { CheckedAction } from 'basalt-ui/core/action'
import { Card } from 'basalt-ui/ui/card'
import { Input } from 'basalt-ui/ui/input'
import { useEffect, useEffectEvent, useRef, type ComponentProps } from 'react'
import { react } from '../../lab/port'
import { board } from './-board'
import { boardView, useBoardView } from './-store'

/** A card as `Board` takes it: a string id, with the core's own beside it. */
export type CardItem = { id: string; core: number; title: string; label: string; estimate: number | null }
type CardMove = Exclude<ComponentProps<typeof KanbanCard<string>>['move'], 'static'>

/**
 * The title field. It is uncontrolled and reads nothing from the board while it is open, so an IME composition is
 * never written over; Enter or leaving commits, Escape keeps the old title.
 */
function TitleField({ card }: { card: CardItem }) {
  const input = useRef<HTMLInputElement>(null)
  const composing = useRef(false)
  const done = useRef(false)

  const close = (title: string | null) => {
    if (done.current) return
    done.current = true
    boardView.edit(null)
    const next = title?.trim()
    if (next && next !== card.title) react(() => board.run({ op: 'rename', id: card.core, title: next }))
  }
  const leave = useEffectEvent(close)

  useEffect(() => {
    const field = input.current
    field?.focus()
    field?.select()
    // A column that scrolls the card out of its window unmounts the field with no blur.
    return () => leave(field?.value ?? null)
  }, [])

  return (
    <Input
      ref={input}
      aria-label="Card title"
      autoComplete="off"
      defaultValue={card.title}
      onInput={() => react(() => {})}
      onCompositionStart={() => {
        composing.current = true
      }}
      onCompositionEnd={(event) => {
        composing.current = false
        if (document.activeElement !== event.currentTarget) close(event.currentTarget.value)
      }}
      onKeyDown={(event) => {
        // Safari ends the composition before the Enter that confirms it, which keeps keyCode 229.
        if (composing.current || event.nativeEvent.isComposing || event.keyCode === 229) return
        if (event.key === 'Enter' || event.key === 'Escape') {
          event.preventDefault()
          event.stopPropagation()
          close(event.key === 'Enter' ? event.currentTarget.value : null)
        }
      }}
      onBlur={(event) => {
        if (!composing.current) close(event.currentTarget.value)
      }}
    />
  )
}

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
      className="h-full rounded-inset p-0.5 data-selected:bg-selected"
      data-selected={selected ? '' : undefined}
      onPointerDown={() => boardView.select(card.core)}
      onFocus={() => boardView.select(card.core)}
      onDoubleClick={(event) => {
        if (!(event.target as Element).closest('button, input, [role="menu"]')) boardView.edit(card.core)
      }}
      onDragStart={(event) => {
        // A drag inside the open field selects text; it must not lift the card.
        if (editing) event.preventDefault()
      }}
    >
      {editing ? (
        <Card flush fill={false}>
          <div className="px-3 py-2">
            <TitleField card={card} />
          </div>
        </Card>
      ) : (
        <KanbanCard
          id={card.id}
          title={card.title}
          chips={[
            { label: card.label },
            { label: card.estimate === null ? 'Estimate' : `${card.estimate} pt`, choices: { label: 'Estimate', items: estimateChoices(card) } },
          ]}
          move={move}
          menu={[
            { id: 'rename', label: 'Rename', run: () => boardView.edit(card.core) },
            { id: 'duplicate', label: 'Duplicate', run: () => react(() => board.run({ op: 'duplicate', id: card.core })) },
            {
              id: 'delete',
              label: 'Delete',
              destructive: true,
              run: () => react(() => board.deleteCard(card.core)),
            },
          ]}
        />
      )}
    </div>
  )
}
