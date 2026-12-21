/** Theme: the screen row fills this page; the shell row leaves the frame and the port hook. */
import { createFileRoute } from '@tanstack/react-router'
import { EmptyState, Page, PageBar } from 'basalt-ui/page'
import { useLabReady } from '../../lab/port'

export const Route = createFileRoute('/_app/theme')({
  component: ThemeScreen,
})

function ThemeScreen() {
  useLabReady('theme')
  return (
    <Page>
      <PageBar title="Theme" />
      <EmptyState title="Not built yet" cause="This screen is built by its own plan row." />
    </Page>
  )
}
