/**
 * The entry: builds the router from `routerDefaults` and mounts it. `routerDefaults` sets preloading,
 * the 300/300 pending timing, structural sharing, scroll restoration and the route transition; the
 * pending, error and not-found components are yours (`components/route-*.tsx`), and a router
 * without a pending component never shows pending at all (`doctor` check 12 fails on a missing one).
 * `Register` below is what types `defineNav`, `navTarget` and every `<Link to>`.
 *
 * Scaffold written by `basalt-ui init` to `src/main.tsx`. This file is yours — `basalt-ui sync` will not overwrite it.
 */
import './index.css'
import { QueryClientProvider } from '@tanstack/react-query'
import { RouterProvider, createRouter, lazyRouteComponent } from '@tanstack/react-router'
import type { ReactNode } from 'react'
import { createRoot } from 'react-dom/client'
import { BasaltProvider, routerDefaults } from 'basalt-ui/router'
import { LucideProvider } from 'lucide-react'
import { MotionConfig } from 'motion/react'
import { RoutePending } from './components/route-pending'
import { initImages } from './lab/image'
import { readPort } from './lab/port'
import { queryClient } from './lab/query'
import { followWindowScheme, resetAppearance, restoreContrast } from './routes/theme/-state'
import { routeTree } from './routeTree.gen'

// The error and not-found screens compose `basalt-ui/page` (about 80 kB gzip), so each is its own
// chunk, fetched at start: a loader that fails offline still has its screen.
const RouteError = lazyRouteComponent(() => import('./components/route-error'), 'RouteError')
const RouteMissing = lazyRouteComponent(() => import('./components/route-missing'), 'RouteMissing')
void RouteError.preload?.()
void RouteMissing.preload?.()

const defaults = routerDefaults()

export const router = createRouter({
  routeTree,
  context: { queryClient },
  ...defaults.options,
  // SPEC SH6: a route change is the app's spring (`routes/_app.tsx`), not the router's timed crossfade.
  defaultViewTransition: false,
  Wrap: ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={queryClient}>{children}</QueryClientProvider>
  ),
  defaultPendingComponent: RoutePending,
  defaultErrorComponent: RouteError,
  defaultNotFoundComponent: RouteMissing,
})
declare module '@tanstack/react-router' {
  interface Register {
    router: typeof router
  }
}

// `link` makes every link prop (`StatCard href`, `CardAction`, `col.entity`) navigate through the router: no document load.
// Push updates: `live={bindInvalidation(queryClient, channel, o)}` here (docs/bind-invalidation.md).
// The icon defaults the shipped basalt rule names (16 px, 1.5 px stroke): one provider per React root.
// The port first: a launch argument may name the screen to open, and `thumbSrc` needs the scheme's origin.
// In a function, never top-level await: a route chunk imports from the entry's chunk, so a navigation
// awaited while this module still evaluates never resolves and nothing renders.
async function boot(): Promise<void> {
  const port = await readPort()
  await initImages().catch(() => undefined)
  if (port.goto) await router.navigate({ to: `/${port.goto}` })

  if (port.goto) resetAppearance()
  restoreContrast()
  followWindowScheme()

  createRoot(document.getElementById('root')!).render(
    <BasaltProvider link={defaults.link}>
      <LucideProvider size={16} strokeWidth={1.5} absoluteStrokeWidth>
        {/* Under the system's reduced motion nothing moves or scales. */}
        <MotionConfig reducedMotion="user">
          <RouterProvider router={router} />
        </MotionConfig>
      </LucideProvider>
    </BasaltProvider>,
  )
}
void boot()
