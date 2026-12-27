// SH6 and SH7: the one spring of the arm's selection and navigation changes, and the key a photo's two ends share.
// Reduced motion needs no code here: nsh places a shared element and lands a motion at once, and the colour
// transitions move nothing.

/** The SPEC's spring, in SwiftUI's terms. */
const RESPONSE = 0.35;
const FRACTION = 0.85;

/** The same spring as nsh takes it: stiffness = (2π / response)², damping = 4π · fraction / response, at mass 1. */
export const SPRING = {
  stiffness: ((2 * Math.PI) / RESPONSE) ** 2,
  damping: (4 * Math.PI * FRACTION) / RESPONSE,
  mass: 1,
} as const;

/** How a shared element moves. */
export const FLIGHT = { type: "spring", ...SPRING } as const;

/** A selection that only recolours: the sidebar's item, a card's border. */
export const RECOLOUR = {
  transitionProperty: "colors",
  transitionTimingFunction: `spring(${SPRING.stiffness}, ${SPRING.damping}, ${SPRING.mass})`,
} as const;

const photoKey = (id: string) => `photo-${id}`;

/** The viewer, as far as the grid's cells care: whether it is up, and on which photo it was opened. */
export interface Viewer {
  viewing: boolean;
  opened: string | null;
}

/**
 * The key of a cell's thumbnail, or null while the cell has handed it to the viewer. A shared element flies when a
 * keyed view is removed and another takes its key in the same commit. So opening removes the opened cell's thumbnail;
 * while the viewer is up no other cell has a key, so a step starts no flight; and closing keys them all again, so the
 * stage flies into the current photo's.
 */
export function cellKey(id: string, viewer: Viewer): string | undefined | null {
  if (!viewer.viewing) return photoKey(id);
  return viewer.opened === id ? null : undefined;
}

/** The key of the viewer's stage: the photo on show. */
export const stageKey = (current: string | null) => photoKey(current ?? "");
