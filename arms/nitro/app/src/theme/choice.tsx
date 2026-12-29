// A button of a segmented row: NitroUI has no button component.
import { TapGestureRecognizer, Text, View } from 'nitro-ui-renderer'
import { useMemo, useRef } from 'react'
import { react } from '../port'
import type { Theme } from './use'

export function Choice({ label, chosen, theme, onPress }: { label: string; chosen?: boolean; theme: Theme; onPress: () => void }) {
  const press = useRef(onPress)
  press.current = onPress
  const taps = useMemo(() => {
    const tap = new TapGestureRecognizer()
    tap.onTap = () => react(() => press.current())
    return [tap]
  }, [])
  return (
    <View
      gestureRecognizers={taps}
      layout={{ flex: 1, height: theme.control, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 6 }}
      style={{ cornerRadius: theme.control / 2, background: chosen ? theme.accent : theme.inset }}
    >
      <Text numberOfLines={1} fontSize={13} fontWeight={chosen ? 'semibold' : 'regular'} color={chosen ? theme.onAccent : theme.ink}>
        {label}
      </Text>
    </View>
  )
}
