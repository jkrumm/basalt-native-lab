import { LabPort } from './LabPort.nitro'
import { LabStore } from './LabStore.nitro'

export type { LabPaths } from './LabPort.nitro'
export type { LabCoreControl } from './LabStore.nitro'
export const labPort = new LabPort()
export const labStore = new LabStore()
