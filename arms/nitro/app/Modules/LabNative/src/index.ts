import { LabPort } from './LabPort.nitro'
import { LabStore } from './LabStore.nitro'

export type { LabPaths } from './LabPort.nitro'
export type { LabCoreControl, LabPhoto } from './LabStore.nitro'
export { LabZoom } from './LabZoom.nitro'
export const labPort = new LabPort()
export const labStore = new LabStore()
