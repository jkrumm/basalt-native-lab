// One square thumbnail: NitroUI's Image with a loader, which asks while the view is on screen and drops it after.
import { Image, View } from 'nitro-ui-renderer'
import { ImageFactory, ImageLoader } from 'nitro-ui-renderer/hybrids'
import { useEffect, useMemo } from 'react'
import { thumbRequest } from './request'
import { scale } from './store'

export function Thumb({ id, side }: { id: string; side: number }) {
  const pixels = Math.ceil(side * scale())
  // Nothing is cached: the image view alone holds the bitmap, so memory follows the cells on screen.
  const [loader, request] = useMemo(() => {
    const own = thumbRequest(id, pixels)
    return [new ImageLoader(async () => ImageFactory.loadFromFileAsync(await own.path()), { allowCaching: false }), own]
  }, [id, pixels])
  useEffect(() => request.cancel, [request])
  // The renderer's image view does not clip what `cover` draws past its frame, so the view around it does.
  return (
    <View layout={{ width: side, height: side, overflow: 'hidden' }} style={{ cornerRadius: 6 }}>
      <Image image={loader} recyclingKey={id} resizeMode="cover" layout={{ width: side, height: side }} />
    </View>
  )
}
