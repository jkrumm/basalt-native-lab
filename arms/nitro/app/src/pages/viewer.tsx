// P2 to P4 and P6: the current photo and its two neighbours side by side, over the filmstrip. NitroUI has no paging, so a
// pan moves the strip of pages and a spring settles it.
import { useFocusEffect, useNavigation } from '@react-navigation/core'
import { labPort, type LabZoom } from 'app-labnative'
import type { StackNavigationProp } from 'nitro-ui-navigation'
import { GestureRecognizerState, PanGestureRecognizer, TapGestureRecognizer, useSafeAreaInsets, useViewSize, View, type ViewRef } from 'nitro-ui-renderer'
import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { Filmstrip } from '../photos/filmstrip'
import { swipeStep } from '../photos/model'
import { thumbRequest } from '../photos/request'
import { photos, usePhotos } from '../photos/store'
import { Zoom } from '../photos/zoom'
import { react } from '../port'
import type { Routes } from '../routes'
import { useTheme } from '../theme/use'

/** Above every photo's long edge: the core never upscales, so this is the photo at its own pixels. */
const ORIGINAL = 16_384
/** SH6. */
const SPRING = { duration: 0.35, damping: 0.85 }

function Page({ id, left, width, current, zoom }: { id: string; left: number; width: number; current: boolean; zoom: { current: LabZoom | null } }) {
  const own = useRef<LabZoom | null>(null)
  const [path, setPath] = useState<string>()
  useEffect(() => {
    let gone = false
    const request = thumbRequest(id, ORIGINAL)
    request.path().then(
      (found) => {
        if (!gone) setPath(found)
      },
      (error: unknown) => {
        if (!gone) console.error(`lab: photo ${id}: ${String(error)}`)
      },
    )
    return () => {
      gone = true
      request.cancel()
    }
  }, [id])
  useLayoutEffect(() => {
    if (current) zoom.current = own.current
    // A photo left behind comes back at fit.
    else own.current?.reset()
  }, [current, zoom])
  return <Zoom ref={own} path={path} layout={{ position: 'absolute', top: 0, bottom: 0, left, width }} />
}

export function Viewer() {
  const theme = useTheme()
  const insets = useSafeAreaInsets()
  const navigation = useNavigation<StackNavigationProp<Routes>>()
  const { ref, size } = useViewSize()
  const width = size?.width ?? 0
  const visible = usePhotos(() => photos.visible)
  const current = usePhotos(() => photos.current)
  const index = current === undefined ? -1 : (photos.position(current) ?? -1)
  const title = photos.photo(current)?.title

  const strip = useRef<ViewRef>(null)
  const zoom = useRef<LabZoom | null>(null)
  /** Where the strip stands, against the new current photo, when a swipe turned the page. */
  const turned = useRef(0)

  const settle = useCallback((from: number) => {
    const view = strip.current
    if (!view) return
    view.setTranslation(from, 0, 0)
    if (from !== 0) view.animateSpring(SPRING.duration, SPRING.damping, () => view.setTranslation(0, 0, 0)).startAnimation()
  }, [])
  useLayoutEffect(() => {
    settle(turned.current)
    turned.current = 0
  }, [current, settle])

  const recognizers = useMemo(() => {
    const pan = new PanGestureRecognizer()
    pan.maximumNumberOfTouches = 1
    // A zoomed photo takes the drag to pan.
    pan.gestureRecognizerShouldBegin = (recognizer, view) => {
      const { x, y } = recognizer.translation(view)
      return !zoom.current?.zoomed && Math.abs(x) > Math.abs(y)
    }
    pan.onPan = (recognizer, view) => {
      const dragged = recognizer.translation(view).x
      if (recognizer.state === GestureRecognizerState.Began || recognizer.state === GestureRecognizerState.Changed) {
        react(() => strip.current?.setTranslation(dragged, 0, 0))
        return
      }
      if (recognizer.state !== GestureRecognizerState.Ended && recognizer.state !== GestureRecognizerState.Cancelled) return
      const at = photos.position(photos.current ?? '') ?? 0
      const page = view.getFrame().width
      const step = recognizer.state === GestureRecognizerState.Ended ? swipeStep(dragged, recognizer.velocity(view).x, page, at, photos.visible.length) : 0
      const next = step === 0 ? undefined : photos.visible[at + step]
      if (!next) return react(() => settle(dragged))
      turned.current = dragged + step * page
      react(() => photos.view(next.id))
    }
    const doubleTap = new TapGestureRecognizer()
    doubleTap.numberOfTapsRequired = 2
    doubleTap.onTap = (recognizer, view) => {
      const { x, y } = recognizer.location(view)
      react(() => zoom.current?.toggle(x, y))
    }
    return [pan, doubleTap]
  }, [settle])

  useEffect(() => {
    if (title !== undefined) navigation.setOptions({ title })
  }, [navigation, title])
  useFocusEffect(
    useCallback(() => {
      labPort.button(false, '', 'info.circle', 'Photo Info', () => {
        const photo = photos.photo(photos.current)
        if (photo) react(() => navigation.navigate('Info', { photo }))
      })
    }, [navigation]),
  )

  return (
    <View layout={{ flex: 1, paddingTop: insets.top, paddingBottom: insets.bottom }} style={{ background: theme.canvas }}>
      <View ref={ref} gestureRecognizers={recognizers} layout={{ flex: 1, overflow: 'hidden' }}>
        <View ref={strip} layout={{ flex: 1 }}>
          {width > 0 &&
            index >= 0 &&
            [-1, 0, 1].map((offset) => {
              const photo = visible[index + offset]
              // Keyed by photo, so the neighbour that was swiped to keeps its loaded view.
              return photo && <Page key={photo.id} id={photo.id} left={offset * width} width={width} current={offset === 0} zoom={zoom} />
            })}
        </View>
      </View>
      <Filmstrip />
    </View>
  )
}
