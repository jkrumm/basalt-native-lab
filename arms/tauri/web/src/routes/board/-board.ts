/** The one controller of the app: the core behind the app's query client. */
import { boardPort } from '../../queries/board'
import { queryClient } from '../../lab/query'
import { createController } from './-controller'

export const board = createController(queryClient, boardPort)
