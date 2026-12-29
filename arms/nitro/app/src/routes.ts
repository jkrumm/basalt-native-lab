import type { LabPhoto } from 'app-labnative'
import type { LabScreen } from './launch'

export type Routes = {
  Tabs: undefined
  Detail: { screen: LabScreen }
  Search: undefined
  /** P6, a sheet. */
  Info: { photo: LabPhoto }
  /** P2 to P4, pushed on the Photos tab's stack. */
  Viewer: undefined
  Contents: undefined
}
