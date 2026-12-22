/**
 * SPEC SH7: the shared element between a grid cell and the viewer's stage. Both draw the photo at its own aspect
 * (`--ar`), the cell covering its square and the stage containing it, under one `layoutId`: motion then moves and
 * scales one rect onto the other without stretching the picture.
 */
import { vars } from 'basalt-ui/core/cn'
import { motion } from 'motion/react'
import { useState } from 'react'
import { SPRING } from '../../lab/spring'
import './-flight.css'

/** The thumbnail each mounted cell has decoded: the stage sizes itself by it and shows it until the photo arrives. */
export const thumbs = new Map<string, { src: string; aspect: number }>()

export const flightId = (id: string) => `photo-${id}`

/**
 * The cell's end of the flight, over the thumbnail of the photo acted on. At rest it is transparent and the
 * thumbnail under it shows; it is drawn only while the photo flies back from the viewer.
 */
export function FlightCell({ id, src, column }: { id: string; src: string; column: number }) {
  const [flying, setFlying] = useState(false)
  const [aspect, setAspect] = useState(() => thumbs.get(id)?.aspect ?? 1)
  return (
    <span
      aria-hidden
      data-photo="box"
      className="pointer-events-none relative z-1 col-start-(--column) row-start-1 flex aspect-square items-center justify-center"
      style={vars({ '--column': String(column + 1), '--ar': String(aspect) })}
    >
      <motion.img
        layoutId={flightId(id)}
        transition={SPRING}
        onLayoutAnimationStart={() => setFlying(true)}
        onLayoutAnimationComplete={() => setFlying(false)}
        onLoad={(event) => {
          const { naturalWidth, naturalHeight } = event.currentTarget
          if (naturalHeight > 0) setAspect(naturalWidth / naturalHeight)
        }}
        src={src}
        alt=""
        draggable={false}
        data-flying={flying}
        data-photo="cover"
        className="invisible max-w-none shrink-0 data-[flying=true]:visible"
      />
    </span>
  )
}
