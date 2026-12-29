// A screen until its row builds it: one line from the core, what the search field holds, and a detail to open (SH5).
import { useNavigation } from '@react-navigation/core'
import { LiquidGlassView } from 'nitro-ui-glass'
import type { StackNavigationProp } from 'nitro-ui-navigation'
import { TapGestureRecognizer, Text, useSafeAreaInsets, View } from 'nitro-ui-renderer'
import { useMemo, useState } from 'react'
import type { LabScreen } from './launch'
import { port, react, useScreen } from './port'
import type { Routes } from './routes'
import { useTheme } from './theme/use'

/** `summary` is read once, from a core that opened. */
export function Page({ screen, summary }: { screen: LabScreen; summary: () => string }) {
  const theme = useTheme()
  const insets = useSafeAreaInsets()
  const navigation = useNavigation<StackNavigationProp<Routes>>()
  const [text] = useState(() => (port.failure ? `Can’t open the lab: ${port.failure}` : summary()))
  const [search, setSearch] = useState('')
  useScreen(screen, setSearch)

  const tap = useMemo(() => {
    const recognizer = new TapGestureRecognizer()
    recognizer.onTap = () => react(() => navigation.navigate('Detail', { screen }))
    return [recognizer]
  }, [navigation, screen])

  return (
    <View layout={{ flex: 1, paddingTop: insets.top + 24, paddingHorizontal: 24, alignItems: 'center' }} style={{ background: theme.canvas }}>
      <Text color={theme.ink}>{text}</Text>
      {search !== '' && <Text color={theme.ink} layout={{ marginTop: 8 }}>{`Search: ${search}`}</Text>}
      <LiquidGlassView interactive gestureRecognizers={tap} layout={{ marginTop: 24, paddingHorizontal: 20, paddingVertical: 12 }} style={{ cornerRadius: 22 }}>
        <Text color={theme.accent}>Details</Text>
      </LiquidGlassView>
    </View>
  )
}
