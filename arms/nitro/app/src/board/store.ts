// The one board of the app, shared by the Board screen and its search sheet.
import { labStore } from 'app-labnative'
import { useSyncExternalStore } from 'react'
import { port } from '../port'
import { createBoard, type Board } from './model'

function open(): Board | undefined {
  if (port.failure) return undefined
  try {
    return createBoard(labStore)
  } catch (error) {
    console.error(`board: ${String(error)}`)
    return undefined
  }
}

let board: Board | undefined
let opened = false

export function theBoard(): Board | undefined {
  if (!opened) {
    opened = true
    board = open()
  }
  return board
}

export function useBoardState(of: Board) {
  return useSyncExternalStore(of.subscribe, of.get)
}
