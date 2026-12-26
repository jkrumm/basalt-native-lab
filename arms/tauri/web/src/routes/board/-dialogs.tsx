/** The two questions a card action asks: which day, which estimate. */
import { ControlHome } from 'basalt-ui/controls'
import { Button } from 'basalt-ui/ui/button'
import { Dialog, DialogContent } from 'basalt-ui/ui/dialog'
import { Input } from 'basalt-ui/ui/input'
import { useState } from 'react'
import { actionLabel } from '../../lab/actions'
import { react } from '../../lab/port'
import { today } from '../../lib/day'
import { board } from './-board'
import { type BoardCard, type Columns, placeOf } from './-model'
import { boardView, useBoardView } from './-store'

const answer = (change: () => Promise<void>) =>
  react(() => {
    boardView.closeDialog()
    return change()
  })

/** The platform's date control; nothing changes until Save, as a half-typed year is a date too. */
function DueForm({ card }: { card: BoardCard }) {
  const [day, setDay] = useState(card.due ?? today())
  return (
    <form
      className="flex flex-col gap-4"
      onSubmit={(event) => {
        event.preventDefault()
        if (day) answer(() => board.setDue(card.id, day))
      }}
    >
      <ControlHome home="command">
        <Input aria-label="Due date" type="date" value={day} min="2000-01-01" max="2999-12-31" required onChange={(event) => setDay(event.target.value)} />
      </ControlHome>
      <div className="flex justify-end gap-2">
        {card.due ? <Button onClick={() => answer(() => board.setDue(card.id, null))}>Clear</Button> : null}
        <Button type="submit" variant="primary">
          Save
        </Button>
      </div>
    </form>
  )
}

function EstimateChoices({ card }: { card: BoardCard }) {
  const choices = [null, ...Array.from({ length: 14 }, (_, n) => n)]
  return (
    <div className="flex flex-wrap gap-2">
      {choices.map((estimate) => (
        <Button
          key={estimate ?? 'none'}
          variant={card.estimate === estimate ? 'primary' : 'secondary'}
          onClick={() => answer(() => board.setEstimate(card.id, estimate))}
        >
          {estimate ?? 'None'}
        </Button>
      ))}
    </div>
  )
}

export function CardDialog({ columns }: { columns: Columns }) {
  const asked = useBoardView((view) => view.dialog)
  const card = asked ? placeOf(columns, asked.id)?.card : undefined
  return (
    <Dialog open={!!card} onOpenChange={(open) => !open && boardView.closeDialog()}>
      {asked && card ? (
        <DialogContent size="sm" title={actionLabel(asked.kind === 'due' ? 'board.set-due' : 'board.set-estimate')} description={card.title}>
          {asked.kind === 'due' ? <DueForm card={card} /> : <EstimateChoices card={card} />}
        </DialogContent>
      ) : null}
    </Dialog>
  )
}
