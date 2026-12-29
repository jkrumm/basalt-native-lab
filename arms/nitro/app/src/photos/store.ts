// The one PhotoStore of the app, filled from the core once.
import { labPort, labStore } from 'app-labnative'
import { useSyncExternalStore } from 'react'
import { port } from '../port'
import { PhotoStore } from './model'

export const photos = new PhotoStore()

/** Re-renders when the part that `read` takes out of the store changes. */
export function usePhotos<T>(read: () => T): T {
  return useSyncExternalStore(photos.subscribe, read)
}

let asked = false

export function loadPhotos() {
  if (asked || port.failure) return
  asked = true
  labStore.photos().then(
    (all) => photos.show(all),
    (error: unknown) => {
      console.error(`lab: catalogue: ${String(error)}`)
      photos.fail(String(error))
    },
  )
}

/** The window's device pixels per point; the lanes differ, so it is never written down. */
export const scale = () => labPort.displayScale()
