/** Due: the dated cards in their groups; a row opens the Board at its card. */
import { useQuery } from '@tanstack/react-query'
import { useNavigate } from '@tanstack/react-router'
import { EmptyState, Page, PageBar } from 'basalt-ui/page'
import { Badge } from 'basalt-ui/ui/badge'
import { Button } from 'basalt-ui/ui/button'
import { react, useLabReady } from '../../lab/port'
import { shortDay, today } from '../../lib/day'
import { boardQuery } from '../../queries/board'
import { boardView } from '../board/-store'
import type { Columns } from '../board/-model'
import { groupDue } from './-groups'

function Groups({ columns }: { columns: Columns }) {
  useLabReady('due')
  const navigate = useNavigate()
  const groups = groupDue(columns, today())
  if (groups.length === 0) return <EmptyState title="No dated cards" cause="No card has a due date." />
  return (
    <div className="flex flex-col gap-6">
      {groups.map((group) => (
        <section key={group.title} aria-label={group.title} className="flex flex-col gap-1">
          <h2 className="m-0 text-sm font-medium text-muted-foreground">{group.title}</h2>
          {group.rows.map(({ card, column }) => (
            <Button
              key={card.id}
              variant="ghost"
              className="w-full"
              onClick={() =>
                react(() => {
                  void navigate({ to: '/board' })
                  boardView.reveal(card.id)
                })
              }
            >
              <span className="flex w-full min-w-0 items-center gap-3">
                <Badge tone={group.title === 'Overdue' ? 'bad' : 'neutral'}>{shortDay(card.due)}</Badge>
                <span className="min-w-0 flex-1 truncate text-left">{card.title}</span>
                <span className="text-muted-foreground">{column}</span>
              </span>
            </Button>
          ))}
        </section>
      ))}
    </div>
  )
}

export function DueScreen() {
  const query = useQuery(boardQuery)
  return (
    <Page>
      <PageBar title="Due" />
      {query.data ? <Groups columns={query.data} /> : query.isError && <EmptyState title="No board" cause={query.error.message} />}
    </Page>
  )
}
