// The theme as the views read it: every colour from the set the choices pick, followed live.
import { labPort } from 'app-labnative'
import { Appearance, processColor, useColorScheme } from 'nitro-ui-renderer'
import { useEffect, useMemo, useRef, useSyncExternalStore } from 'react'
import { choose, getTheme, setSystemContrast, subscribeTheme } from './settings'
import { CONTROL_HEIGHT, rolesOf, setId, type Settings } from './tokens'

setSystemContrast(labPort.increasedContrast())
labPort.watchContrast(setSystemContrast)

/** T1: the bars and system controls follow the chosen scheme too. */
export function setScheme(scheme: Settings['scheme']) {
  Appearance.setColorScheme(scheme === 'system' ? 'auto' : scheme)
  choose({ scheme })
}

/** The navigation bar's toggle (SH2): the other of what is on screen. */
export const toggleScheme = () => setScheme(Appearance.getColorScheme() === 'dark' ? 'light' : 'dark')

export function useTheme() {
  const { settings, systemContrast } = useSyncExternalStore(subscribeTheme, getTheme)
  const dark = useColorScheme() === 'dark'
  const id = setId(settings, dark, systemContrast)
  return useMemo(() => {
    const roles = rolesOf(id, settings.accent)
    return {
      id,
      settings,
      control: CONTROL_HEIGHT[settings.density],
      role: (name: string) => roles[name]!,
      canvas: roles['surface.canvas']!,
      inset: roles['surface.inset']!,
      card: roles['surface.card']!,
      field: roles['surface.field']!,
      raised: roles['surface.raised']!,
      ink: roles['ink.ink']!,
      muted: roles['ink.ink-muted']!,
      faint: roles['ink.ink-faint']!,
      accent: roles['brand.brand-fill']!,
      onAccent: roles['brand.on-brand']!,
      link: roles['brand.brand']!,
    }
  }, [id, settings])
}

export type Theme = ReturnType<typeof useTheme>

/** T4 on the navigation bar. Glass is what it starts with, so it is touched only once Solid was chosen. */
export function useSolidBars() {
  const { settings, canvas } = useTheme()
  const touched = useRef(false)
  const solid = settings.glass === 'solid'
  useEffect(() => {
    if (!solid && !touched.current) return
    touched.current = true
    labPort.solidBars(solid ? processColor(canvas) : undefined)
  }, [solid, canvas])
}
