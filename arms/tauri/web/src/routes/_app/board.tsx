/** Board: the route; the screen is `../board/`. */
import { createFileRoute } from '@tanstack/react-router'
import { BoardScreen } from '../board/-screen'

export const Route = createFileRoute('/_app/board')({
  component: BoardScreen,
})
