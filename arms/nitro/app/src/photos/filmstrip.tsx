// P3: every photo in a row under the viewer, the current one in the middle. A drag scrubs and a tap picks; the list only
// follows, so the recognizers sit on the view around it.
import { List, ListDataSource, PanGestureRecognizer, TapGestureRecognizer, View, useViewSize, GestureRecognizerState, type ListRenderers } from 'nitro-ui-renderer'
import { useLayoutEffect, useMemo, useState } from 'react'
import { react } from '../port'
import { useTheme } from '../theme/use'
import { scrubIndex, STRIP_PITCH, STRIP_SIDE, tappedIndex } from './model'
import { photos, usePhotos } from './store'
import { Thumb } from './thumb'

type Strip = { thumb: string }

function StripCell({ id }: { id: string }) {
  const theme = useTheme()
  const current = usePhotos(() => photos.current === id)
  return (
    <View layout={{ width: STRIP_PITCH, height: STRIP_SIDE, paddingHorizontal: (STRIP_PITCH - STRIP_SIDE) / 2 }}>
      <Thumb id={id} side={STRIP_SIDE} />
      {current && (
        <View layout={{ position: 'absolute', top: 0, left: (STRIP_PITCH - STRIP_SIDE) / 2, width: STRIP_SIDE, height: STRIP_SIDE, borderWidth: 3 }} style={{ borderColor: theme.accent, cornerRadius: 6 }} />
      )}
    </View>
  )
}

const renderers: ListRenderers<Strip> = { thumb: ({ item }) => <StripCell id={item.data} /> }

const show = (index: number) => {
  const photo = photos.visible[index]
  if (photo && photo.id !== photos.current) react(() => photos.view(photo.id))
}
const currentIndex = () => photos.position(photos.current ?? '') ?? 0

export function Filmstrip() {
  const { ref, size } = useViewSize()
  const width = size?.width ?? 0
  const visible = usePhotos(() => photos.visible)
  const current = usePhotos(() => photos.current)
  const [source] = useState(() => new ListDataSource<Strip>())

  useLayoutEffect(() => {
    source.replaceData(visible.map((photo) => ({ type: 'thumb', key: photo.id, data: photo.id, width: STRIP_PITCH })))
  }, [source, visible])

  const recognizers = useMemo(() => {
    let start = 0
    const pan = new PanGestureRecognizer()
    pan.onPan = (recognizer, view) => {
      if (recognizer.state === GestureRecognizerState.Began) start = currentIndex()
      if (recognizer.state === GestureRecognizerState.Began || recognizer.state === GestureRecognizerState.Changed) {
        show(scrubIndex(start, recognizer.translation(view).x, photos.visible.length))
      }
    }
    const tap = new TapGestureRecognizer()
    tap.onTap = (recognizer, view) => show(tappedIndex(currentIndex(), recognizer.location(view).x, view.getFrame().width, photos.visible.length))
    return [pan, tap]
  }, [])

  const margin = Math.max(0, (width - STRIP_PITCH) / 2)
  return (
    <View ref={ref} gestureRecognizers={recognizers} layout={{ height: STRIP_SIDE + 16 }}>
      {width > 0 && (
        <List
          horizontal
          dataSource={source}
          renderers={renderers}
          anchorItem={current ? { type: 'thumb', key: current, alignment: 0.5 } : undefined}
          estimatedItemSize={STRIP_PITCH}
          contentPadding={{ left: margin, right: margin, top: 8, bottom: 8 }}
          showsHorizontalScrollIndicator={false}
          isUserInteractionEnabled={false}
          layout={{ flex: 1 }}
        />
      )}
    </View>
  )
}
