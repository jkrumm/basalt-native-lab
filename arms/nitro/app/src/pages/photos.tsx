import { labStore } from 'app-labnative'
import { Page } from '../page'

export function Photos() {
  return <Page screen="photos" summary={() => `${labStore.photoCount().toLocaleString('en-US')} photos`} />
}
