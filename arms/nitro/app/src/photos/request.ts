// One view's claim on a thumbnail: it asks and cancels under its own number, so another view of the same photo keeps its request.
import { labStore } from 'app-labnative'

let owners = 0

export function thumbRequest(id: string, pixels: number) {
  owners += 1
  const owner = owners
  return {
    path: () => labStore.thumbPath(id, pixels, owner),
    cancel: () => labStore.cancelThumb(id, pixels, owner),
  }
}
