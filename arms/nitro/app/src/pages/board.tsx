import { labStore } from 'app-labnative'
import { Page } from '../page'

export function Board() {
  return <Page screen="board" summary={() => `${labStore.cardCount().toLocaleString('en-US')} cards`} />
}
