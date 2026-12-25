// R6: the contents sheet is its own route; a picked heading reaches the list on the screen under it through here.
type Jump = { chapter: number; at: number };

let listener: ((to: Jump) => void) | undefined;

export function onJump(next: (to: Jump) => void) {
  listener = next;
  return () => {
    if (listener === next) listener = undefined;
  };
}

export const jumpTo = (to: Jump) => listener?.(to);
