// P1 and P5: the grid of the whole catalogue, a native list with one row of cells per item.
import { useFocusEffect, useNavigation } from '@react-navigation/core'
import { labPort } from 'app-labnative'
import type { StackNavigationProp } from 'nitro-ui-navigation'
import { Image, List, ListDataSource, TapGestureRecognizer, Text, useSafeAreaInsets, useViewSize, View, type ListRenderers } from 'nitro-ui-renderer'
import { useCallback, useEffect, useLayoutEffect, useMemo, useState } from 'react'
import { cellSide, columnCount, GAP, READY_COUNT, rows, type Row } from '../photos/model'
import { loadPhotos, photos, usePhotos } from '../photos/store'
import { Thumb } from '../photos/thumb'
import { port, react, useScreen } from '../port'
import type { Routes } from '../routes'
import { useTheme } from '../theme/use'

type Rows = { row: Row & { side: number } }

const search = (text: string) => photos.filter(text)
const ready = () => labPort.readyWithImages('photos', photos.loaded ? Math.min(READY_COUNT, photos.visible.length) : READY_COUNT)

function Cell({ id, side }: { id: string; side: number }) {
  const theme = useTheme()
  const selected = usePhotos(() => photos.selection.has(id))
  const navigation = useNavigation<StackNavigationProp<Routes>>()
  // The cell is recycled: the recognizer is made again with the photo it now shows.
  const tap = useMemo(() => {
    const recognizer = new TapGestureRecognizer()
    recognizer.onTap = () =>
      react(() => {
        if (photos.tap(id)) navigation.navigate('Viewer')
      })
    return [recognizer]
  }, [id, navigation])
  return (
    <View gestureRecognizers={tap} layout={{ width: side, height: side }} style={{ background: theme.inset, cornerRadius: 6 }}>
      <Thumb id={id} side={side} />
      {selected && (
        <View layout={{ position: 'absolute', top: 0, left: 0, width: side, height: side, borderWidth: 3, justifyContent: 'flex-end', alignItems: 'flex-end', padding: 4 }} style={{ borderColor: theme.accent, cornerRadius: 6 }}>
          <Image image={{ sfSymbol: 'checkmark.circle.fill' }} resizeMode="contain" layout={{ width: 22, height: 22 }} style={{ tintColor: theme.accent }} />
        </View>
      )}
    </View>
  )
}

const renderers: ListRenderers<Rows> = {
  row: ({ item }) => (
    <View layout={{ flexDirection: 'row', columnGap: GAP }}>
      {item.data.photos.map((photo, column) => (
        // Keyed by column, so a recycled row keeps its cells and only their photos change.
        <Cell key={column} id={photo.id} side={item.data.side} />
      ))}
    </View>
  ),
}

export function Photos() {
  const theme = useTheme()
  const insets = useSafeAreaInsets()
  const { ref, size } = useViewSize()
  const visible = usePhotos(() => photos.visible)
  const selecting = usePhotos(() => photos.selecting)
  const failure = usePhotos(() => photos.failure) ?? port.failure
  const columns = size ? columnCount(size.width) : 0
  const side = size ? cellSide(size.width, columns) : 0
  const [source] = useState(() => new ListDataSource<Rows>())

  useScreen('photos', search, { ready })
  useEffect(loadPhotos, [])
  useLayoutEffect(() => {
    if (columns === 0) return
    source.replaceData(rows(visible, columns).map((row) => ({ type: 'row', key: row.key, data: { ...row, side }, height: side + GAP })))
  }, [source, visible, columns, side])
  const header = useCallback(() => {
    labPort.button(true, selecting ? 'Done' : 'Select', '', selecting ? 'Done' : 'Select', () => react(() => photos.toggleSelecting()))
  }, [selecting])
  // After `useScreen`: the search field and the scheme toggle are on the bar by then.
  useFocusEffect(header)

  return (
    <View ref={ref} layout={{ flex: 1 }} style={{ background: theme.canvas }}>
      {failure ? (
        <Text color={theme.ink} layout={{ marginTop: insets.top + 24, marginHorizontal: 24 }}>{`Can’t read the photos: ${failure}`}</Text>
      ) : (
        <List dataSource={source} renderers={renderers} estimatedItemSize={side > 0 ? side + GAP : 100} contentPadding={{ top: insets.top, bottom: insets.bottom }} layout={{ flex: 1 }} />
      )}
    </View>
  )
}
