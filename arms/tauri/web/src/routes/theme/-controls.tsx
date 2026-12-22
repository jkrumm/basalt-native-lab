/** The theme's controls: the scheme, accent and density through basalt's switcher, and the persisted contrast. */
import { AppearanceSwitcher, FormField, FormSection } from 'basalt-ui/controls'
import { Segmented } from 'basalt-ui/ui/segmented'
import { ACCENTS, CONTRASTS, type Contrast, contrast } from './-state'

const CONTRAST_LABELS: Record<Contrast, string> = { follow: 'System', more: 'More', off: 'Off' }

export function ThemeControls() {
  return (
    <>
      <FormSection title="Appearance">
        <AppearanceSwitcher accents={ACCENTS} rows={['scheme', 'accent', 'density']} />
      </FormSection>
      <FormSection title="Contrast">
        <FormField label="Contrast" control={contrast} layout="row">
          {(bind) => (
            <Segmented
              aria-label="Contrast"
              value={bind.value}
              onValueChange={bind.onValueChange}
              options={CONTRASTS.map((v) => ({ value: v, label: CONTRAST_LABELS[v] }))}
            />
          )}
        </FormField>
      </FormSection>
    </>
  )
}
