// The hello twin's only screen (PROTOCOL.md section 1): the shell with nothing in it, and the port's two signposts.
import { useRouterState } from '@tanstack/react-router'
import { useEffect, useRef } from 'react'
import { react, useLabReady, type Screen } from './port'

/** Built with `VITE_LAB_HELLO=1` (scripts/tauri-build.sh). */
export const HELLO = import.meta.env.VITE_LAB_HELLO === '1'

export function HelloScreen() {
  const screen = useRouterState({ select: (state) => state.location.pathname.slice(1) || 'photos' }) as Screen
  const first = useRef(screen)
  useLabReady(screen)
  useEffect(() => {
    if (screen !== first.current) react(() => {})
  }, [screen])
  return <div data-lab-hello="" />
}
