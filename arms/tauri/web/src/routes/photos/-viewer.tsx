/**
 * SPEC P2 to P4: basalt-ui's `Lightbox` pages by the arrows and draws the filmstrip, which follows the current photo.
 * The strip scrubs by drag. One thing is added through its `renderImage` seam: a zoom layer on the stage (pinch
 * or scroll to zoom, drag to pan, double click for 1:1).
 */
import { Lightbox, type LightboxImageProps, type LightboxItem } from 'basalt-ui/ui/lightbox'
import { Button } from 'basalt-ui/ui/button'
import { cn, vars } from 'basalt-ui/core/cn'
import { Info } from 'lucide-react'
import { motion } from 'motion/react'
import {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
  type PointerEvent,
  type ReactNode,
} from 'react'
import { thumbEdge, thumbSrc } from '../../lab/image'
import { SPRING } from '../../lab/spring'
import { flightId, thumbs } from './-flight'

/** The largest edge the `lab` scheme serves; the core never upscales, so this is the photo's own size. */
export const STAGE_EDGE = 4096
/** A thumbnail of the strip, in CSS px (`size-14`). */
const THUMB = 56

export type Size = { width: number; height: number }
/** `scale` is CSS px per image px, `null` while the photo fits the stage; `x` and `y` move its centre. */
export type Zoom = { scale: number | null; x: number; y: number }

export const FIT: Zoom = { scale: null, x: 0, y: 0 }

export function fitScale(image: Size, box: Size): number {
  return Math.min(box.width / image.width, box.height / image.height)
}

/** 1:1: one image pixel per device pixel. */
export function actualScale(): number {
  return 1 / window.devicePixelRatio
}

/** Keeps the scale between fit and 1:1 and the photo's edges from leaving the stage. */
export function clampZoom(zoom: Zoom, image: Size, box: Size): Zoom {
  if (zoom.scale === null) return FIT
  const fit = fitScale(image, box)
  const actual = actualScale()
  const scale = Math.min(Math.max(zoom.scale, Math.min(fit, actual)), Math.max(fit, actual))
  if (Math.abs(scale - fit) < 0.001) return FIT
  const maxX = Math.max(0, (image.width * scale - box.width) / 2)
  const maxY = Math.max(0, (image.height * scale - box.height) / 2)
  return {
    scale,
    x: Math.min(Math.max(zoom.x, -maxX), maxX),
    y: Math.min(Math.max(zoom.y, -maxY), maxY),
  }
}

/** Zooms to `scale` holding the point `at` (relative to the stage's centre) where it is. */
export function zoomAt(zoom: Zoom, scale: number, at: { x: number; y: number }, image: Size, box: Size): Zoom {
  const factor = scale / (zoom.scale ?? fitScale(image, box))
  return clampZoom(
    { scale, x: at.x - (at.x - zoom.x) * factor, y: at.y - (at.y - zoom.y) * factor },
    image,
    box,
  )
}

/** Hands the screen the stage's fit and 1:1 toggle (Cmd-0). */
export type RegisterZoom = (toggle: (() => void) | null) => void

/** WebKit's pinch event; Chromium sends a wheel event with `ctrlKey` instead. */
type GestureEvent = Event & { scale: number; clientX: number; clientY: number }

type StageProps = {
  id: string
  /** The viewer is opening: a step to another photo is not a flight (SH7), it swaps at once. */
  opening: boolean
  image: LightboxImageProps
  register: RegisterZoom
}

function Stage({ id, opening, image, register }: StageProps) {
  const [transition] = useState(() => (opening ? SPRING : { duration: 0 }))
  const thumb = thumbs.get(id)
  const stage = useRef<HTMLDivElement>(null)
  const [natural, setNatural] = useState<Size | null>(null)
  const [zoom, setZoom] = useState<Zoom>(FIT)
  const current = useRef(zoom)
  current.current = zoom

  /** `next` sees the stage and the pointer, both relative to the stage's centre. */
  const change = useCallback(
    (client: { clientX: number; clientY: number } | null, next: (z: Zoom, at: { x: number; y: number }, box: Size) => Zoom) => {
      const element = stage.current
      if (!element) return
      const rect = element.getBoundingClientRect()
      const at = client
        ? { x: client.clientX - rect.left - rect.width / 2, y: client.clientY - rect.top - rect.height / 2 }
        : { x: 0, y: 0 }
      setZoom((z) => next(z, at, { width: rect.width, height: rect.height }))
    },
    [],
  )

  const actual = useCallback(
    (client: { clientX: number; clientY: number } | null) => {
      if (!natural) return
      change(client, (z, at, box) => (z.scale === null ? zoomAt(z, actualScale(), at, natural, box) : FIT))
    },
    [change, natural],
  )

  useEffect(() => {
    register(() => actual(null))
    return () => register(null)
  }, [register, actual])

  useEffect(() => {
    const element = stage.current
    if (!element || !natural) return
    const onWheel = (event: WheelEvent) => {
      event.preventDefault()
      change(event, (z, at, box) => {
        const scale = z.scale ?? fitScale(natural, box)
        // A pinch arrives as ctrl-wheel with small deltas, a wheel notch with large ones.
        const speed = event.ctrlKey ? 0.01 : 0.002
        return zoomAt(z, scale * Math.exp(-event.deltaY * speed), at, natural, box)
      })
    }
    let pinchedFrom = 1
    const onGestureStart = (event: Event) => {
      event.preventDefault()
      const rect = element.getBoundingClientRect()
      pinchedFrom = current.current.scale ?? fitScale(natural, { width: rect.width, height: rect.height })
    }
    const onGestureChange = (event: Event) => {
      event.preventDefault()
      const pinch = event as GestureEvent
      change(pinch, (z, at, box) => zoomAt(z, pinchedFrom * pinch.scale, at, natural, box))
    }
    const options = { passive: false }
    element.addEventListener('wheel', onWheel, options)
    element.addEventListener('gesturestart', onGestureStart, options)
    element.addEventListener('gesturechange', onGestureChange, options)
    return () => {
      element.removeEventListener('wheel', onWheel)
      element.removeEventListener('gesturestart', onGestureStart)
      element.removeEventListener('gesturechange', onGestureChange)
    }
  }, [change, natural])

  const zoomed = zoom.scale !== null && natural !== null
  const dragged = useRef<{ id: number; x: number; y: number } | null>(null)
  const onDragStart = (event: PointerEvent<HTMLDivElement>) => {
    // A drag on a zoomed photo is not the viewer's swipe to the next one.
    event.stopPropagation()
    if (!event.isPrimary || event.button > 0) return
    dragged.current = { id: event.pointerId, x: event.clientX, y: event.clientY }
    event.currentTarget.setPointerCapture?.(event.pointerId)
  }
  const onDrag = (event: PointerEvent<HTMLDivElement>) => {
    const from = dragged.current
    if (!natural || from === null || from.id !== event.pointerId) return
    const dx = event.clientX - from.x
    const dy = event.clientY - from.y
    dragged.current = { ...from, x: event.clientX, y: event.clientY }
    change(null, (z, _, box) => clampZoom({ scale: z.scale, x: z.x + dx, y: z.y + dy }, natural, box))
  }
  const endDrag = () => {
    dragged.current = null
  }
  const aspect = thumb?.aspect ?? (natural ? natural.width / natural.height : 1)
  return (
    <div
      ref={stage}
      // Clipped only while zoomed: the flight from the grid starts outside the stage.
      className={cn('relative min-h-0 w-full flex-1', zoomed && 'overflow-hidden')}
      onDoubleClick={actual}
      onPointerDown={zoomed ? onDragStart : undefined}
      onPointerMove={zoomed ? onDrag : undefined}
      onPointerUp={zoomed ? endDrag : undefined}
      onPointerCancel={zoomed ? endDrag : undefined}
    >
      <span
        data-photo="box"
        className="absolute inset-0 flex items-center justify-center"
        style={vars({ '--ar': String(aspect) })}
      >
        <motion.img
          layoutId={flightId(id)}
          // A zoom or a pan is not a flight.
          layoutDependency={id}
          transition={transition}
          src={image.src}
          alt={image.alt ?? ''}
          draggable={false}
          data-zoom={zoomed ? 'actual' : 'fit'}
          data-photo={zoomed ? undefined : 'contain'}
          onLoad={(event) => {
            const { naturalWidth: width, naturalHeight: height } = event.currentTarget
            if (width > 0) setNatural({ width, height })
          }}
          className={
            zoomed
              ? 'absolute top-(--top) left-(--left) h-(--h) w-(--w) max-w-none select-none'
              : 'max-w-none shrink-0 bg-(image:--poster) bg-cover select-none'
          }
          style={vars({
            // The grid's thumbnail, until the photo is decoded.
            '--poster': thumb ? `url("${thumb.src}")` : 'none',
            ...(zoomed
              ? {
                  '--w': `${natural.width * zoom.scale!}px`,
                  '--h': `${natural.height * zoom.scale!}px`,
                  '--left': `calc(50% + ${zoom.x - (natural.width * zoom.scale!) / 2}px)`,
                  '--top': `calc(50% + ${zoom.y - (natural.height * zoom.scale!) / 2}px)`,
                }
              : {}),
          })}
        />
      </span>
    </div>
  )
}

export type PhotoViewerProps = {
  ids: readonly string[]
  /** The photo shown, `null` while the viewer is closed. */
  index: number | null
  onIndexChange: (index: number) => void
  onClose: () => void
  registerZoom: RegisterZoom
  onInfo: () => void
  info: ReactNode
}

export function PhotoViewer({ ids, index, onIndexChange, onClose, registerZoom, onInfo, info }: PhotoViewerProps) {
  const open = index !== null
  const thumbPx = thumbEdge(THUMB)
  // Only while open: a closed viewer over 10,000 photos builds nothing.
  const items = useMemo<LightboxItem[]>(
    () =>
      open
        ? ids.map((id, i) => ({
            src: thumbSrc(id, STAGE_EDGE),
            thumb: thumbSrc(id, thumbPx),
            alt: `Number ${i + 1}`,
          }))
        : [],
    [open, ids, thumbPx],
  )
  const wasOpen = useRef(false)
  useEffect(() => {
    wasOpen.current = open
  }, [open])

  if (!open) return null
  return (
    <Lightbox
      label="Photo"
      items={items}
      index={index}
      onIndexChange={onIndexChange}
      open={open}
      onOpenChange={(next) => {
        if (!next) onClose()
      }}
      actions={
        <Button variant="ghost" shape="icon" aria-label="Photo info" onClick={onInfo}>
          <Info />
        </Button>
      }
      renderImage={(props, role) =>
        role === 'stage' ? (
          <Stage id={ids[index]!} opening={!wasOpen.current} image={props} register={registerZoom} />
        ) : (
          <img {...props} alt="" />
        )
      }
    >
      {info}
    </Lightbox>
  )
}
