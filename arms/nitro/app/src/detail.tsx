// SH5: what a screen opens as a sheet. The screen rows put their details here.
import { Text, useSafeAreaInsets, View } from 'nitro-ui-renderer'
import { useTheme } from './theme/use'
import type { Routes } from './routes'

export function Detail({ route }: { route: { params: Routes['Detail'] } }) {
  const theme = useTheme()
  const insets = useSafeAreaInsets()
  return (
    <View layout={{ flex: 1, alignItems: 'center', paddingTop: insets.top + 24 }} style={{ background: theme.canvas }}>
      <Text color={theme.ink}>{`Details of ${route.params.screen}`}</Text>
    </View>
  )
}
