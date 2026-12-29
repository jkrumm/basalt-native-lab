// B4: a field and the best matching cards, in a sheet (SH5). Return picks the first one.
import { useNavigation } from '@react-navigation/core'
import { LabBox, type LabCard } from 'app-labnative'
import type { StackNavigationProp } from 'nitro-ui-navigation'
import {
  Keyboard,
  List,
  ListDataSource,
  TapGestureRecognizer,
  Text,
  TextInput,
  useSafeAreaInsets,
  View,
  type ListRenderers,
  type TextInputRef,
} from 'nitro-ui-renderer'
import { useEffect, useMemo, useRef, useState } from 'react'
import { searchCards } from '../board/search'
import { theBoard } from '../board/store'
import { react } from '../port'
import type { Routes } from '../routes'
import { useTheme } from '../theme/use'

const LIMIT = 20

interface Result {
  card: LabCard
  column: string
  onPick: (card: LabCard) => void
}
type Rows = { result: Result }

function ResultRow({ card, column, onPick }: Result) {
  const theme = useTheme()
  const latest = useRef(() => onPick(card))
  latest.current = () => onPick(card)
  const tap = useMemo(() => {
    const recognizer = new TapGestureRecognizer()
    recognizer.onTap = () => latest.current()
    return [recognizer]
  }, [])
  return (
    <View gestureRecognizers={tap} layout={{ flexDirection: 'row', gap: 12, paddingHorizontal: 16, paddingVertical: 12 }}>
      <Text color={theme.ink} numberOfLines={1} layout={{ flex: 1 }}>
        {card.title}
      </Text>
      <Text color={theme.muted}>{column}</Text>
    </View>
  )
}

const renderers: ListRenderers<Rows> = { result: ({ item }) => <ResultRow {...item.data} /> }

export function Search() {
  const theme = useTheme()
  const insets = useSafeAreaInsets()
  const navigation = useNavigation<StackNavigationProp<Routes>>()
  const field = useRef<TextInputRef>(null)
  const [query, setQuery] = useState('')
  const [source] = useState(() => new ListDataSource<Rows>())
  const [{ columns, cards }] = useState(() => {
    const state = theBoard()?.get()
    return { columns: state?.columns ?? [], cards: state?.columns.flatMap((c) => state.cards[c.id] ?? []) ?? [] }
  })
  const results = useMemo(() => searchCards(query, cards, LIMIT), [query, cards])

  const pick = (card: LabCard) =>
    react(() => {
      void Keyboard.dismiss()
      theBoard()?.reveal(card.id)
      navigation.goBack()
    })

  useEffect(() => {
    react()
    // The sheet's views are not in the window yet, and only a view in the window takes the focus.
    const focus = setTimeout(() => field.current?.focus(), 400)
    return () => clearTimeout(focus)
  }, [])
  useEffect(() => {
    source.replaceData(
      results.map((card) => ({
        type: 'result' as const,
        key: String(card.id),
        data: { card, column: columns.find((c) => c.id === card.columnId)?.title ?? '', onPick: pick },
      })),
    )
  }, [results])

  return (
    <View layout={{ flex: 1, paddingTop: insets.top + 8 }} style={{ background: theme.canvas }}>
      <LabBox onReturn={() => results[0] && pick(results[0])} layout={{ paddingHorizontal: 16 }}>
        <View layout={{ paddingHorizontal: 12 }} style={{ background: theme.field, cornerRadius: 10 }}>
          <TextInput ref={field} placeholder="Search cards" onTextChanged={(change) => react(() => setQuery(change.text))} />
        </View>
      </LabBox>
      <List dataSource={source} renderers={renderers} estimatedItemSize={44} layout={{ flex: 1 }} />
    </View>
  )
}
