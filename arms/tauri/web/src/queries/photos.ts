/** The two reads of the Photos screen. The catalogue never changes while the app runs. */
import { queryOptions } from '@tanstack/react-query'
import { invoke } from '../lab/native'

export type PhotoInfo = { title: string; author: string; licence: string; landingUrl: string }

export const photosIndexQuery = queryOptions({
  queryKey: ['photos-index'],
  queryFn: () => invoke<string[]>('photos_index'),
  staleTime: Number.POSITIVE_INFINITY,
  retry: false,
})

export function photoInfoQuery(id: string | undefined) {
  return queryOptions({
    queryKey: ['photo-info', id],
    queryFn: () => invoke<PhotoInfo>('photo_info', { id }),
    enabled: id !== undefined,
    staleTime: Number.POSITIVE_INFINITY,
  })
}
