/** Theme: the controls of the appearance and the token preview. */
import { createFileRoute } from '@tanstack/react-router'
import { FormSection } from 'basalt-ui/controls'
import { Page, PageBar } from 'basalt-ui/page'
import { useLabReady } from '../../lab/port'
import { ThemeControls } from '../theme/-controls'
import { ThemePreview } from '../theme/-preview'

export const Route = createFileRoute('/_app/theme')({
  component: ThemeScreen,
})

/** The iPhone trial's note on its data (scripts/tauri-ios.sh sets it); unset in the Mac arms. */
const ABOUT: string | undefined = import.meta.env.VITE_LAB_ABOUT

function ThemeScreen() {
  useLabReady('theme')
  return (
    <Page>
      <PageBar title="Theme" />
      <ThemeControls />
      <ThemePreview />
      {ABOUT ? (
        <FormSection title="About" description={ABOUT}>
          {null}
        </FormSection>
      ) : null}
    </Page>
  )
}
