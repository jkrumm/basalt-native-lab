// R6: the contents sheet is its own route; a picked chapter reaches the list on the screen under it through here.
let listener: ((chapter: number) => void) | undefined;

export function onJump(next: (chapter: number) => void) {
  listener = next;
  return () => {
    if (listener === next) listener = undefined;
  };
}

export const jumpTo = (chapter: number) => listener?.(chapter);
