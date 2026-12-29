// The Board (B1 to B7): four columns, two a page under a chip row, a recycling list each. Drag, the context menu and the end
// of an edit are UIKit's through the module's LabBox.
import { useFocusEffect, useNavigation } from '@react-navigation/core'
import { LabBox, labPort, type LabCard, type LabColumn } from 'app-labnative'
import type { StackNavigationProp } from 'nitro-ui-navigation'
import {
  Keyboard,
  List,
  ListDataSource,
  ScrollView,
  ScrollViewContent,
  TapGestureRecognizer,
  Text,
  TextInput,
  useKeyboardInset,
  useSafeAreaInsets,
  useViewSize,
  View,
  type ListRenderers,
  type TextInputRef,
} from 'nitro-ui-renderer'
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import type { Board as Model, BoardState } from '../board/model'
import { theBoard, useBoardState } from '../board/store'
import { Page } from '../page'
import { react, useScreen } from '../port'
import type { Routes } from '../routes'
import { useTheme } from '../theme/use'

/** The columns a page holds: the next one stays in sight, so a card can be dragged to it. */
const PER_PAGE = 2

interface Row {
  card: LabCard
  board: Model
  columns: LabColumn[]
  selected: boolean
  editing: boolean
  onDrawn: (column: number) => void
}
type Rows = { card: Row }

function useTap(onTap: () => void) {
  const latest = useRef(onTap)
  latest.current = onTap
  return useMemo(() => {
    const recognizer = new TapGestureRecognizer()
    recognizer.onTap = () => react(() => latest.current())
    return [recognizer]
  }, [])
}

function CardRow({ card, board, columns, selected, editing, onDrawn }: Row) {
  const theme = useTheme()
  const field = useRef<TextInputRef>(null)
  const tap = useTap(() => board.tap(card.id))
  useEffect(() => onDrawn(card.columnId), [card.columnId, onDrawn])
  useEffect(() => {
    if (editing) field.current?.focus()
  }, [editing, card.id])
  return (
    <LabBox
      cardId={card.id}
      moveTo={columns.map((c) => c.title)}
      inColumn={columns.findIndex((c) => c.id === card.columnId)}
      onDropCard={(id) => react(() => board.dropOnCard(id, card.id))}
      onMove={(index) => react(() => board.moveToEnd(card.id, columns[index]!.id))}
      onDuplicate={() => react(() => board.duplicate(card.id))}
      onDelete={() => react(() => board.remove(card.id))}
      // The field can end while React is committing the change that removes it.
      onEditEnd={(text) => queueMicrotask(() => react(() => board.commit(card.id, text)))}
      gestureRecognizers={tap}
      layout={{ paddingHorizontal: 6, paddingVertical: 4 }}
    >
      <View layout={{ padding: 10, borderWidth: 2 }} style={{ background: theme.card, cornerRadius: 10, borderColor: selected ? theme.accent : theme.card }}>
        {editing ? (
          // UIKit draws the character; `lab.presented` is what s09 times it by.
          <TextInput key={card.id} ref={field} defaultValue={card.title} onTextChanged={() => react()} layout={{ height: 22 }} />
        ) : (
          <Text color={theme.ink} fontWeight="semibold" numberOfLines={1}>
            {card.title}
          </Text>
        )}
        <Text color={theme.muted} fontSize={14} numberOfLines={2} layout={{ marginTop: 4 }}>
          {card.body}
        </Text>
        <Text color={theme.muted} fontSize={12} layout={{ marginTop: 4 }}>
          {card.label}
        </Text>
      </View>
    </LabBox>
  )
}

const renderers: ListRenderers<Rows> = { card: ({ item }) => <CardRow {...item.data} /> }

const sameRow = (a: Row, b: Row) =>
  a.selected === b.selected &&
  a.editing === b.editing &&
  a.card.columnId === b.card.columnId &&
  a.card.title === b.card.title &&
  a.card.body === b.card.body &&
  a.card.label === b.card.label

interface ColumnProps {
  board: Model
  state: BoardState
  column: LabColumn
  search: string
  width: number
  onDrawn: (column: number) => void
}

function Column({ board, state, column, search, width, onDrawn }: ColumnProps) {
  const theme = useTheme()
  const [source] = useState(
    () => new ListDataSource<Rows>({ isContentEqualByType: { card: (a, b) => sameRow(a.data, b.data) } }),
  )
  const { columns, selected, editing, reveal } = state
  const cards = state.cards[column.id]
  const query = search.toLowerCase()
  const shown = useMemo(() => (cards ?? []).filter((c) => c.title.toLowerCase().includes(query)), [cards, query])
  useEffect(() => {
    source.replaceData(
      shown.map((card) => ({
        type: 'card' as const,
        key: String(card.id),
        data: { card, board, columns, selected: selected === card.id, editing: editing === card.id, onDrawn },
      })),
    )
  }, [source, shown, board, columns, selected, editing, onDrawn])
  const anchor = shown.some((c) => c.id === reveal) ? { type: 'card' as const, key: String(reveal), alignment: 0.5 } : undefined
  return (
    <LabBox onDropCard={(id) => react(() => board.moveToEnd(id, column.id))} layout={{ width, paddingHorizontal: 4 }}>
      <View layout={{ flex: 1, overflow: 'hidden' }} style={{ background: theme.inset, cornerRadius: 12 }}>
        <View layout={{ flexDirection: 'row', justifyContent: 'space-between', paddingHorizontal: 12, paddingVertical: 8 }}>
          <Text color={theme.ink} fontWeight="bold">
            {column.title}
          </Text>
          <Text color={theme.muted}>{String(shown.length)}</Text>
        </View>
        <List dataSource={source} renderers={renderers} anchorItem={anchor} estimatedItemSize={110} layout={{ flex: 1 }} />
      </View>
    </LabBox>
  )
}

function Chip({ board, column, on, onShow }: { board: Model; column: LabColumn; on: boolean; onShow: () => void }) {
  const theme = useTheme()
  const tap = useTap(onShow)
  return (
    <LabBox
      onDropCard={(id) =>
        react(() => {
          board.moveToEnd(id, column.id)
          onShow()
        })
      }
      gestureRecognizers={tap}
      layout={{ flex: 1, paddingHorizontal: 3 }}
    >
      <View layout={{ alignItems: 'center', paddingVertical: 8 }} style={{ background: on ? theme.accent : theme.field, cornerRadius: 17 }}>
        <Text color={on ? theme.onAccent : theme.ink} fontSize={14} fontWeight="medium" numberOfLines={1}>
          {column.title}
        </Text>
      </View>
    </LabBox>
  )
}

function Columns({ board }: { board: Model }) {
  const theme = useTheme()
  const insets = useSafeAreaInsets()
  const keyboard = useKeyboardInset()
  const navigation = useNavigation<StackNavigationProp<Routes>>()
  const state = useBoardState(board)
  const [search, setSearch] = useState('')
  const [page, setPage] = useState(0)
  /** The pager's request: the page in the last digit, and a count so the same page can be asked for again. */
  const [goTo, setGoTo] = useState(0)
  const [laidOut] = useState(() => new Set<number>())
  const drawn = useRef(false)
  const { ref, size } = useViewSize()

  // `lab.ready` waits for the cards of the columns on screen, not for the empty columns (spec/comparability.md).
  const onDrawn = useCallback(
    (column: number) => {
      laidOut.add(column)
      const { columns, cards } = board.get()
      if (drawn.current || !columns.slice(0, PER_PAGE).every((c) => !cards[c.id]?.length || laidOut.has(c.id))) return
      drawn.current = true
      labPort.ready('board')
    },
    [board, laidOut],
  )
  // A later focus finds the cards on screen; the first one comes before them.
  const ready = useCallback(() => {
    if (drawn.current) labPort.ready('board')
  }, [])
  useScreen('board', setSearch, { ready })
  useFocusEffect(
    useCallback(() => {
      labPort.boardBar(
        () => react(() => board.undo()),
        () => react(() => board.redo()),
        () =>
          react(() => {
            void Keyboard.dismiss()
            navigation.navigate('Search')
          }),
      )
      return () => void Keyboard.dismiss()
    }, [board, navigation]),
  )

  const show = (index: number) => {
    setPage(index)
    setGoTo((previous) => (Math.floor(previous / 10) + 1) * 10 + index)
  }
  const { columns, cards, reveal } = state
  useEffect(() => {
    if (reveal === undefined) return
    const column = columns.findIndex((c) => cards[c.id]?.some((card) => card.id === reveal))
    if (column >= 0) show(Math.floor(column / PER_PAGE))
    // The list keeps a row anchored until the user drags; dropping the anchor lets the same card be picked again.
    const clear = setTimeout(() => board.reveal(undefined), 1000)
    return () => clearTimeout(clear)
  }, [reveal])

  return (
    <View layout={{ flex: 1, paddingTop: insets.top + 8, paddingBottom: insets.bottom + keyboard }} style={{ background: theme.canvas }}>
      <View layout={{ flexDirection: 'row', paddingHorizontal: 5, paddingBottom: 8 }}>
        {columns.map((column, index) => (
          <Chip
            key={column.id}
            board={board}
            column={column}
            on={Math.floor(index / PER_PAGE) === page}
            onShow={() => show(Math.floor(index / PER_PAGE))}
          />
        ))}
      </View>
      {state.notice && (
        <Text color={theme.ink} layout={{ paddingHorizontal: 12, paddingBottom: 8 }}>
          {state.notice}
        </Text>
      )}
      <LabBox ref={ref} goTo={goTo} layout={{ flex: 1 }}>
        {size && (
          <ScrollView
            onScroll={(event) => setPage(Math.round(event.contentOffset.x / size.width))}
            showsHorizontalScrollIndicator={false}
            contentInsetAdjustmentBehavior="never"
            layout={{ flexDirection: 'row' }}
          >
            {/* Without an explicit width the content stays as wide as the viewport: chips still scroll, a swipe does not. */}
            <ScrollViewContent layout={{ flexDirection: 'row', flexShrink: 0, width: (size.width / PER_PAGE) * columns.length, height: size.height }}>
              {columns.map((column) => (
                <Column
                  key={column.id}
                  board={board}
                  state={state}
                  column={column}
                  search={search}
                  width={size.width / PER_PAGE}
                  onDrawn={onDrawn}
                />
              ))}
            </ScrollViewContent>
          </ScrollView>
        )}
      </LabBox>
    </View>
  )
}

export function Board() {
  const board = theBoard()
  return board ? <Columns board={board} /> : <Page screen="board" summary={() => 'The board can’t be read.'} />
}
