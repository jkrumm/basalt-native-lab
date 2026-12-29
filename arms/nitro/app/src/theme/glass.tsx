// T4: a floating control's surface, glass or solid.
import { LiquidGlassView } from 'nitro-ui-glass'
import { View, type ViewProps } from 'nitro-ui-renderer'
import { useTheme } from './use'

export function Glass({ children, layout, radius }: { children: ViewProps['children']; layout?: ViewProps['layout']; radius: number }) {
  const theme = useTheme()
  if (theme.settings.glass === 'on') {
    return (
      <LiquidGlassView key="glass" layout={layout} style={{ cornerRadius: radius }}>
        {children}
      </LiquidGlassView>
    )
  }
  return (
    <View key="solid" layout={layout} style={{ cornerRadius: radius, background: theme.raised }}>
      {children}
    </View>
  )
}
