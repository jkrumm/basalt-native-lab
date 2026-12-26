/** Due: the route; the screen is `../due/`. */
import { createFileRoute } from '@tanstack/react-router'
import { DueScreen } from '../due/-screen'

export const Route = createFileRoute('/_app/due')({
  component: DueScreen,
})
