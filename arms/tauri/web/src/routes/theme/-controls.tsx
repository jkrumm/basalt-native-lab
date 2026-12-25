/** The theme's controls: the scheme, accent and density through basalt's switcher, and the persisted contrast. */
import { AppearanceSwitcher, FormField, FormSection } from 'basalt-ui/controls'
import { Segmented } from 'basalt-ui/ui/segmented'
import { reactToClick } from '../../lab/port'
import { ACCENTS, CONTRASTS, MATERIALS, type Contrast, type Material, contrast, material } from './-state'

const CONTRAST_LABELS: Record<Contrast, string> = { follow: 'System', more: 'More', off: 'Off' }
const MATERIAL_LABELS: Record<Material, string> = { glass: 'On', solid: 'Solid' }

export function ThemeControls() {
  return (
    // `contents`: the wrapper lays nothing out, it only hears each control's click before the control does.
    <div className="contents" role="presentation" onClickCapture={reactToClick('button, [role="radio"]')}>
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
      <FormSection title="Glass">
        <FormField label="Glass" control={material} layout="row">
          {(bind) => (
            <Segmented
              aria-label="Glass"
              value={bind.value}
              onValueChange={bind.onValueChange}
              options={MATERIALS.map((v) => ({ value: v, label: MATERIAL_LABELS[v] }))}
            />
          )}
        </FormField>
      </FormSection>
    </div>
  )
}
