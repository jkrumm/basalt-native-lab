/**
 * The pathless `_app` layout: the shell every screen renders in. SH1: the rail is the sidebar, one `defineNav`.
 * SH2: the header carries the search (it opens the palette) and the scheme toggle. SH4: the palette and the native
 * menu run the same commands (`lab/commands.tsx`).
 */
import { useQuery } from '@tanstack/react-query'
import { Outlet, createFileRoute, useNavigate, useRouterState } from '@tanstack/react-router'
import { useControl } from 'basalt-ui'
import { ToastHost } from 'basalt-ui/page'
import { AppShell, CommandPalette } from 'basalt-ui/shell'
import { Moon } from 'lucide-react'
import { motion } from 'motion/react'
import { useEffect, useRef, useState } from 'react'
import { HELLO, HelloScreen } from '../lab/hello'
import { COMMANDS, useBindHost, useNativeActions } from '../lab/commands'
import { react, reactToClick } from '../lab/port'
import { SPRING } from '../lab/spring'
import { NAV } from '../lib/nav'
import { boardQuery } from '../queries/board'
import { cardGroups } from './board/-palette'
import { material, toggleScheme } from '../routes/theme/-state'

export const Route = createFileRoute('/_app')({
  component: AppLayout,
})

const noop = () => {}

/** SPEC SH6: a screen arrives on the spring. The first one is drawn in place, so a cold start waits on nothing. */
function ScreenSpring() {
  const screen = useRouterState({ select: (state) => state.matches.at(-1)?.routeId })
  const first = useRef(screen)
  const moved = useRef(false)
  moved.current ||= screen !== first.current
  return (
    <motion.div
      key={screen}
      // `h-full`, not `flex-1`: the shell's main is a block, and a fill page (Photos) needs a definite height
      // to bound its grid. Without it the grid is as tall as its 10,000 rows and Chromium scrolls nothing.
      className="flex h-full min-h-0 flex-col"
      initial={moved.current ? { opacity: 0, y: 12 } : false}
      animate={{ opacity: 1, y: 0 }}
      transition={SPRING}
      // Keeps this spring off the Web Animations API: WKWebView keeps an element removed after `Element.animate` ran on it,
      // and here that is a whole screen on every visit. motion hands a value to WAAPI only without `onUpdate`.
      onUpdate={noop}
    >
      <Outlet />
    </motion.div>
  )
}

function AppLayout() {
  const [paletteOpen, setPaletteOpen] = useState(false)
  const navigate = useNavigate()
  // Read when the palette opens: the cards it lists are the board's.
  const board = useQuery({ ...boardQuery, enabled: paletteOpen })
  useBindHost(
    (to) => void navigate({ to }),
    () => setPaletteOpen(true),
  )
  useNativeActions()
  const [chrome] = useControl(material)
  // basalt's sidebar has no seam: its links' clicks are heard on the way down, before the router moves.
  useEffect(() => {
    const onClick = reactToClick('nav a[href]')
    document.addEventListener('click', onClick, true)
    return () => document.removeEventListener('click', onClick, true)
  }, [])
  return (
    <AppShell
      nav={NAV}
      brand={{ name: 'Basalt Lab' }}
      material={chrome}
      search={{ onOpen: () => react(() => setPaletteOpen(true)) }}
      globalActions={[
        { id: 'scheme', kind: 'button', label: 'Toggle color scheme', icon: Moon, onClick: () => react(toggleScheme) },
      ]}
    >
      {HELLO ? <HelloScreen /> : <ScreenSpring />}
      <CommandPalette
        commands={COMMANDS}
        open={paletteOpen}
        // Opening is an input; closing follows a pick, which has reacted already.
        onOpenChange={(open) => (open ? react(() => setPaletteOpen(true)) : setPaletteOpen(false))}
        groups={(query) => cardGroups(board.data ?? [], query, () => void navigate({ to: '/board' }))}
      />
      <ToastHost />
    </AppShell>
  )
}
