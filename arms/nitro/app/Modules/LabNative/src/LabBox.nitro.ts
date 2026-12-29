import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/NativeLabBox'

/**
 * A container view with what NitroUI 0.8.0 has no component for: the system's drag and drop (B2), its context menu (B5),
 * the end of a text field's editing (B3, B4) and paging of a scroll view (B1). Each part is on only where its props are set.
 */
@iOS({ language: 'swift', implementation: { className: 'HybridNativeLabBox' } })
export declare class NativeLabBox extends View {
  public constructor()
  /** Over 0: the view can be picked up and dragged as this card. */
  cardId: number
  /** The column titles of the menu's "Move to"; with any, a long press opens the menu. */
  moveTo: string[]
  /** The index in `moveTo` of the column the card is in. */
  inColumn: number
  /** Over -1: the child scroll view pages, and a change scrolls to page `goTo % 10`. */
  goTo: number
  onDropCard: ((id: number) => void) | undefined
  onMove: ((column: number) => void) | undefined
  onDuplicate: (() => void) | undefined
  onDelete: (() => void) | undefined
  /** A text field inside stopped being edited. */
  onEditEnd: ((text: string) => void) | undefined
  /** Return was pressed in a text field inside. */
  onReturn: (() => void) | undefined
}
