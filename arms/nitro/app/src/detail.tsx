// SH5: what a screen opens as a sheet. The screen rows put their details here.
import { Text, useSafeAreaInsets, View } from 'nitro-ui-renderer'
import { useRoles } from './theme'
import type { Routes } from './routes'

export function Detail({ route }: { route: { params: Routes['Detail'] } }) {
  const roles = useRoles()
  const insets = useSafeAreaInsets()
  return (
    <View layout={{ flex: 1, alignItems: 'center', paddingTop: insets.top + 24 }} style={{ background: roles.canvas }}>
      <Text color={roles.ink}>{`Details of ${route.params.screen}`}</Text>
    </View>
  )
}
