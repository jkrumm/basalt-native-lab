/** Photos (SPEC P1 to P6): the grid, the viewer over it and the info of the photo acted on. */
import { useQuery } from '@tanstack/react-query'
import { createFileRoute } from '@tanstack/react-router'
import { EmptyState, Page, PageAside, PageBar } from 'basalt-ui/page'
import { Info } from 'lucide-react'
import { LayoutGroup } from 'motion/react'
import { useCallback, useEffect, useReducer, useRef, useState } from 'react'
import { host } from '../../lab/commands'
import { react, readyAfterPresent } from '../../lab/port'
import { photosIndexQuery } from '../../queries/photos'
import { PhotoGrid, type Modifiers } from '../photos/-grid'
import { PhotoFacts } from '../photos/-info'
import { EMPTY_SELECTION, selectionReducer } from '../photos/-selection'
import { PhotoViewer } from '../photos/-viewer'

export const Route = createFileRoute('/_app/photos')({
  component: PhotosScreen,
})

const NO_PHOTOS: readonly string[] = []

function PhotosScreen() {
  const index = useQuery(photosIndexQuery)
  const ids = index.data ?? NO_PHOTOS
  const [selection, dispatch] = useReducer(selectionReducer, EMPTY_SELECTION)
  const [viewing, setViewing] = useState<number | null>(null)
  const [reveal, setReveal] = useState<number | null>(null)
  const [infoOpen, setInfoOpen] = useState(false)
  const zoomToggle = useRef<(() => void) | null>(null)

  const registerZoom = useCallback((toggle: (() => void) | null) => {
    zoomToggle.current = toggle
  }, [])

  const clamp = (i: number) => Math.min(Math.max(i, 0), ids.length - 1)
  const view = useCallback(
    (at: number) => {
      setViewing(at)
      dispatch({ type: 'view', all: ids, index: at })
      setReveal(at)
    },
    [ids],
  )
  const step = (by: number) => {
    if (ids.length === 0) return
    if (viewing !== null) return view(clamp(viewing + by))
    const next = selection.cursor === null ? 0 : clamp(selection.cursor + by)
    dispatch({ type: 'pick', all: ids, index: next })
    setReveal(next)
  }
  const toggleInfo = () => setInfoOpen((open) => !open)

  // The menu's commands arrive here already wrapped in `react`.
  const commands: Record<string, () => void> = {
    'photos.next': () => step(1),
    'photos.prev': () => step(-1),
    'photos.zoom': () => zoomToggle.current?.(),
    'photos.info': toggleInfo,
  }
  const selectAll = () => {
    if (viewing !== null) return false
    dispatch({ type: 'all', all: ids })
    return true
  }
  const latest = useRef({ commands, selectAll })
  latest.current = { commands, selectAll }
  useEffect(() => {
    host.photos = (id) => latest.current.commands[id]?.()
    host.selectAllPhotos = () => latest.current.selectAll()
    return () => {
      host.photos = () => {}
      host.selectAllPhotos = () => false
    }
  }, [])

  const onPick = (at: number, modifiers: Modifiers) =>
    react(() => dispatch({ type: 'pick', all: ids, index: at, ...modifiers }))
  const onView = useCallback((at: number) => react(() => view(at)), [view])

  const shown = viewing !== null ? ids[viewing] : selection.cursor === null ? undefined : ids[selection.cursor]

  return (
    <Page fill>
      {/* SH7: the grid and the viewer share each photo's layoutId. */}
      <LayoutGroup>
      <PageBar title="Photos" actions={[{ id: 'info', label: 'Photo info', icon: Info, onClick: () => react(toggleInfo) }]} />
      {index.isError ? (
        <EmptyState title="No photos" cause={index.error.message} />
      ) : (
        <PhotoGrid
          ids={ids}
          selected={selection.ids}
          cursor={selection.cursor}
          reveal={reveal}
          onPick={onPick}
          onOpen={onView}
          onStep={(by) => react(() => step(by))}
          onReady={readyAfterPresent}
        />
      )}
      {infoOpen && viewing === null ? (
        <PageAside title="Photo info" dock="always" width={280}>
          <PhotoFacts id={shown} />
        </PageAside>
      ) : null}
      <PhotoViewer
        ids={ids}
        index={viewing}
        onIndexChange={onView}
        onClose={() => react(() => setViewing(null))}
        registerZoom={registerZoom}
        onInfo={() => react(toggleInfo)}
        info={infoOpen ? <PhotoFacts id={shown} /> : null}
      />
      </LayoutGroup>
    </Page>
  )
}
