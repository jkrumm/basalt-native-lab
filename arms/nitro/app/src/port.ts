// The port (docs/PROTOCOL.md section 4): the launch arguments onto the core hooks, and the signposts.
import { useFocusEffect } from '@react-navigation/core'
import { labPort, labStore } from 'app-labnative'
import { useCallback, useEffect, useSyncExternalStore } from 'react'
import { parseLaunch, type LabScreen, type Launch } from './launch'
import { toggleScheme } from './theme/use'

/** The floor twin (PROTOCOL.md section 1): the shell, no core. Set by env/hello.env (arms/nitro/build.sh). */
export const HELLO = process.env.NITRO_PUBLIC_LAB_HELLO === '1'

interface Opened {
  launch: Launch
  failure?: string
}

function open(): Opened {
  let launch: Launch = { reset: false }
  try {
    launch = parseLaunch(labPort.launchArguments())
    if (HELLO) {
      if (launch.control === 'ballast') labPort.twinBallast()
      return { launch }
    }
    const paths = labPort.prepare(launch.reset)
    labStore.open(paths.database, paths.dataset, paths.thumbs)
    if (launch.control) labStore.setControl(launch.control)
    return { launch }
  } catch (error) {
    console.error(`lab: ${String(error)}`)
    return { launch, failure: String(error) }
  }
}

/** Opened once, at launch. */
export const port: Opened = open()

let reactions = 0
const listeners = new Set<() => void>()
const subscribe = (listener: () => void) => {
  listeners.add(listener)
  return () => void listeners.delete(listener)
}

/** The reaction to an input: held back by the input-delay control, then counted for `PresentedSignal`. */
export function react(reaction?: () => void) {
  if (port.launch.control === 'input-delay' && !HELLO && !port.failure) labStore.inputDelay()
  reaction?.()
  reactions += 1
  listeners.forEach((listener) => listener())
}

/**
 * `lab.presented`, mounted once at the root: the count changes in the same batch as the reaction's own state, so its effect
 * runs after the commit that holds the reaction, and the module stamps the next frame.
 */
export function PresentedSignal() {
  const count = useSyncExternalStore(subscribe, () => reactions)
  useEffect(() => {
    if (count > 0) labPort.presented()
  }, [count])
  return null
}

let launched = false

interface ScreenExtras {
  /** Signals `lab.ready` where the content arrives later. */
  ready?: () => void
  /** R6's bar button, on the Reader alone. */
  onContents?: () => void
}

/**
 * What a screen owes the port each time it comes into focus: its navigation bar's search field and scheme toggle (SH2),
 * the reaction to the input that brought it, and `lab.ready` (`ready` where the content arrives later). A lab that failed to open signals nothing.
 */
export function useScreen(screen: LabScreen, onSearch: (text: string) => void, { ready, onContents }: ScreenExtras = {}) {
  useFocusEffect(
    useCallback(() => {
      labPort.header(
        (text) => react(() => onSearch(text)),
        () => react(toggleScheme),
        onContents && (() => react(onContents)),
      )
      // The first screen of a launch answers no input; every later focus answers a tab tap or a closed sheet.
      if (launched) react()
      launched = true
      if (port.failure) return
      if (ready) ready()
      else labPort.ready(screen)
    }, [screen, onSearch, ready, onContents]),
  )
}
