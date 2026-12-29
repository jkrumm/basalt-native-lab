import { labStore } from 'app-labnative'
import { Page } from '../page'

export function Reader() {
  return <Page screen="reader" summary={() => `${labStore.chapterCount()} chapters`} />
}
