/**
 * The pathless `_app` layout: the shell every screen renders in. SH1: the rail is the sidebar, one `defineNav`.
 * SH2: the header carries the search (it opens the palette) and the scheme toggle. SH4: the palette and the native
 * menu run the same commands (`lab/commands.tsx`).
 */
import { Outlet, createFileRoute, useNavigate } from '@tanstack/react-router'
import { ToastHost } from 'basalt-ui/page'
import { AppShell, CommandPalette } from 'basalt-ui/shell'
import { Moon } from 'lucide-react'
import { useState } from 'react'
import { COMMANDS, useBindHost, useNativeActions } from '../lab/commands'
import { NAV } from '../lib/nav'
import { toggleScheme } from '../routes/theme/-state'

export const Route = createFileRoute('/_app')({
  component: AppLayout,
})

function AppLayout() {
  const [paletteOpen, setPaletteOpen] = useState(false)
  const navigate = useNavigate()
  useBindHost((to) => void navigate({ to }))
  useNativeActions()
  return (
    <AppShell
      nav={NAV}
      brand={{ name: 'Basalt Lab' }}
      search={{ onOpen: () => setPaletteOpen(true) }}
      globalActions={[
        { id: 'scheme', kind: 'button', label: 'Toggle color scheme', icon: Moon, onClick: toggleScheme },
      ]}
    >
      <Outlet />
      <CommandPalette commands={COMMANDS} open={paletteOpen} onOpenChange={setPaletteOpen} />
      <ToastHost />
    </AppShell>
  )
}
