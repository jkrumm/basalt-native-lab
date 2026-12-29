// The hello twin's screen (PROTOCOL.md section 1): the tab shell with nothing in it, and the port's signposts.
import { View } from 'nitro-ui-renderer'
import type { LabScreen } from './launch'
import { useScreen } from './port'
import { useRoles } from './theme'

const ignore = () => {}

export function Hello({ screen }: { screen: LabScreen }) {
  useScreen(screen, ignore)
  return <View layout={{ flex: 1 }} style={{ background: useRoles().canvas }} />
}
