import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativeLabBox } from './LabBox.nitro'

export interface LabBoxProps extends SharedViewProps {
  cardId?: number
  moveTo?: string[]
  inColumn?: number
  goTo?: number
  onDropCard?: (id: number) => void
  onMove?: (column: number) => void
  onDuplicate?: () => void
  onDelete?: () => void
  onEditEnd?: (text: string) => void
  onReturn?: () => void
}

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    LabBox: { view: NativeLabBox; props: LabBoxProps }
  }
}

export const LabBox = registerView('LabBox', () => new NativeLabBox(), {
  ...viewPropsSetters,
  cardId: (view, value) => { view.cardId = value ?? 0 },
  moveTo: (view, value) => { view.moveTo = value ?? [] },
  inColumn: (view, value) => { view.inColumn = value ?? 0 },
  goTo: (view, value) => { view.goTo = value ?? -1 },
  onDropCard: (view, value) => { view.onDropCard = value },
  onMove: (view, value) => { view.onMove = value },
  onDuplicate: (view, value) => { view.onDuplicate = value },
  onDelete: (view, value) => { view.onDelete = value },
  onEditEnd: (view, value) => { view.onEditEnd = value },
  onReturn: (view, value) => { view.onReturn = value },
})
