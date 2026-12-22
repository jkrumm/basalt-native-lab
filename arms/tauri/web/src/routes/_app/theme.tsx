/** Theme: the controls of the appearance and the token preview. The glass (T4) waits on a shell seam, see spec/PARITY.md. */
import { createFileRoute } from '@tanstack/react-router'
import { Page, PageBar } from 'basalt-ui/page'
import { useLabReady } from '../../lab/port'
import { ThemeControls } from '../theme/-controls'
import { ThemePreview } from '../theme/-preview'

export const Route = createFileRoute('/_app/theme')({
  component: ThemeScreen,
})

function ThemeScreen() {
  useLabReady('theme')
  return (
    <Page>
      <PageBar title="Theme" />
      <ThemeControls />
      <ThemePreview />
    </Page>
  )
}
