// R6: the headings in a sheet; a tap closes it and jumps.
import { useNavigation } from '@react-navigation/core'
import type { StackNavigationProp } from 'nitro-ui-navigation'
import { List, ListDataSource, TapGestureRecognizer, Text, View, type ListRenderers } from 'nitro-ui-renderer'
import { memo, useMemo, useState } from 'react'
import { readCorpus } from '../pages/reader'
import { react } from '../port'
import type { Routes } from '../routes'
import { useTheme } from '../theme/use'
import { contents, type Heading } from './document'
import { jumpTo } from './jump'

const Row = memo(function Row({ heading }: { heading: Heading }) {
  const theme = useTheme()
  const navigation = useNavigation<StackNavigationProp<Routes>>()
  const taps = useMemo(() => {
    const tap = new TapGestureRecognizer()
    return [tap]
  }, [])
  taps[0]!.onTap = () =>
    react(() => {
      jumpTo(heading.section)
      navigation.goBack()
    })
  return (
    <View gestureRecognizers={taps} layout={{ minHeight: theme.control, justifyContent: 'center', paddingLeft: heading.level === 1 ? 20 : 36, paddingRight: 20, paddingVertical: 6 }}>
      <Text color={theme.ink} fontWeight={heading.level === 1 ? 'semibold' : 'regular'}>
        {heading.title}
      </Text>
    </View>
  )
})

const renderers: ListRenderers<{ heading: Heading }> = { heading: ({ item }) => <Row heading={item.data} /> }

export function Contents() {
  const theme = useTheme()
  const [source] = useState(() => {
    const source = new ListDataSource<{ heading: Heading }>()
    source.replaceData(contents(readCorpus().sections).map((data) => ({ type: 'heading' as const, key: String(data.section), data })))
    return source
  })
  return (
    <View layout={{ flex: 1 }} style={{ background: theme.canvas }}>
      <List dataSource={source} renderers={renderers} layout={{ flex: 1 }} />
    </View>
  )
}
