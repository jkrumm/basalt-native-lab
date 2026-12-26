/** Keeps the native menu in step with `allowed`, and opens "Due" when a notification was chosen. */
import { useQuery } from '@tanstack/react-query'
import { useRouterState } from '@tanstack/react-router'
import { useEffect, useRef } from 'react'
import { boardQuery } from '../queries/board'
import { useBoardView } from '../routes/board/-store'
import { ACTIONS, allowed, type Situation } from './actions'
import { invoke, listen } from './native'
import { situation } from './situation'

export const disabledIds = (at: Situation): string[] => ACTIONS.filter((a) => !allowed(a, at)).map((a) => a.id)

export function useMenuState(): void {
  const path = useRouterState({ select: (state) => state.location.pathname })
  // Read only: a move changes what is allowed, and this redraws with it.
  useQuery({ ...boardQuery, enabled: false })
  useBoardView((view) => view)
  const disabled = disabledIds(situation(path)).join(' ')
  useEffect(() => {
    void invoke('lab_menu_state', { disabled: disabled ? disabled.split(' ') : [] }).catch(() => undefined)
  }, [disabled])
}

export function useDueNotification(openDue: () => void): void {
  const open = useRef(openDue)
  open.current = openDue
  useEffect(() => {
    // The event only rings: what was chosen is taken from Rust, so a click that launched the app is heard too.
    const take = () =>
      void invoke<boolean>('lab_due_take')
        .then((chosen) => chosen && open.current())
        .catch(() => undefined)
    const off = listen('lab-due', take)
    void off.then(take)
    return () => void off.then((stop) => stop())
  }, [])
}
