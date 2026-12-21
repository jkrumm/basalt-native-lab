/** Board: the screen row fills this page; the shell row leaves the frame and the port hook. */
import { createFileRoute } from '@tanstack/react-router'
import { EmptyState, Page, PageBar } from 'basalt-ui/page'
import { useLabReady } from '../../lab/port'

export const Route = createFileRoute('/_app/board')({
  component: BoardScreen,
})

function BoardScreen() {
  useLabReady('board')
  return (
    <Page>
      <PageBar title="Board" />
      <EmptyState title="Not built yet" cause="This screen is built by its own plan row." />
    </Page>
  )
}
