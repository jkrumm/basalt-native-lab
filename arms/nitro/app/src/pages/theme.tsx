// SPEC T1 to T6: the preview of every role and the type scale, under a floating panel with the five choices.
import { ScrollView, ScrollViewContent, Text, useSafeAreaInsets, View } from 'nitro-ui-renderer'
import { useState } from 'react'
import { useScreen } from '../port'
import { Choice } from '../theme/choice'
import { Glass } from '../theme/glass'
import { choose } from '../theme/settings'
import { ACCENTS, CONTRASTS, DENSITIES, GLASSES, RADIUS, rolesOf, ROLES, SCHEMES, TYPE_SCALE } from '../theme/tokens'
import { setScheme, useTheme, type Theme as Look } from '../theme/use'

const SCHEME_LABEL = { light: 'Light', dark: 'Dark', system: 'Auto' }
const CONTRAST_LABEL = { on: 'Contrast', off: 'Standard', system: 'Follow' }
const GLASS_LABEL = { on: 'Glass', solid: 'Solid' }
const DENSITY_LABEL = { compact: 'Compact', regular: 'Regular' }

function Segments<Value extends string>({ values, chosen, label, theme, onPick }: {
  values: readonly Value[]
  chosen: Value
  label: (value: Value) => string
  theme: Look
  onPick: (value: Value) => void
}) {
  return (
    <View layout={{ flexDirection: 'row', gap: 4 }}>
      {values.map((value) => (
        <Choice key={value} label={label(value)} chosen={value === chosen} theme={theme} onPress={() => onPick(value)} />
      ))}
    </View>
  )
}

function Controls({ theme }: { theme: Look }) {
  const { settings } = theme
  return (
    <Glass radius={RADIUS * 2} layout={{ padding: 10, gap: 6 }}>
      <Segments values={SCHEMES} chosen={settings.scheme} label={(value) => SCHEME_LABEL[value]} theme={theme} onPick={setScheme} />
      <Segments values={CONTRASTS} chosen={settings.contrast} label={(value) => CONTRAST_LABEL[value]} theme={theme} onPick={(contrast) => choose({ contrast })} />
      <Segments values={ACCENTS} chosen={settings.accent} label={(value) => value} theme={theme} onPick={(accent) => choose({ accent })} />
      <View layout={{ flexDirection: 'row', gap: 12 }}>
        <View layout={{ flex: 1 }}>
          <Segments values={GLASSES} chosen={settings.glass} label={(value) => GLASS_LABEL[value]} theme={theme} onPick={(glass) => choose({ glass })} />
        </View>
        <View layout={{ flex: 1 }}>
          <Segments values={DENSITIES} chosen={settings.density} label={(value) => DENSITY_LABEL[value]} theme={theme} onPick={(density) => choose({ density })} />
        </View>
      </View>
    </Glass>
  )
}

function Preview({ theme }: { theme: Look }) {
  const roles = rolesOf(theme.id, theme.settings.accent)
  return (
    <View layout={{ gap: 8 }}>
      <Text numberOfLines={1} fontSize={13} color={theme.muted}>{`Set: ${theme.id}, ${theme.settings.accent}`}</Text>
      <View layout={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8 }}>
        {ROLES.map((role) => (
          <View key={role} layout={{ width: '31%', padding: 6, gap: 4, borderWidth: 1 }} style={{ cornerRadius: RADIUS, borderColor: theme.faint, background: theme.card }}>
            <View layout={{ height: 28 }} style={{ cornerRadius: RADIUS / 2, background: roles[role]! }} />
            <Text numberOfLines={1} fontSize={11} color={theme.ink}>{role.split('.')[1]!}</Text>
          </View>
        ))}
      </View>
      {TYPE_SCALE.map(({ id, size }) => (
        <Text key={id} numberOfLines={1} fontSize={size} color={theme.ink}>{`${id} ${size} pt`}</Text>
      ))}
    </View>
  )
}

const noSearch = () => {}

export function Theme() {
  const theme = useTheme()
  const insets = useSafeAreaInsets()
  const [panel, setPanel] = useState(0)
  useScreen('theme', noSearch)
  return (
    <View layout={{ flex: 1 }} style={{ background: theme.canvas }}>
      <ScrollView>
        <ScrollViewContent layout={{ paddingHorizontal: 16, paddingTop: 12, paddingBottom: panel + 16 }}>
          <Preview theme={theme} />
        </ScrollViewContent>
      </ScrollView>
      <View
        layout={{ position: 'absolute', left: 12, right: 12, bottom: insets.bottom + 8 }}
        ref={(view) => {
          if (view) setPanel(view.getFrame().height)
        }}
      >
        <Controls theme={theme} />
      </View>
    </View>
  )
}
