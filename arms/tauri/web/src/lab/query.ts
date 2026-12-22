/** The app's one query client: the screens read it through the provider, the commands write to it directly. */
import { createQueryClient } from 'basalt-ui/data'

export const queryClient = createQueryClient()
