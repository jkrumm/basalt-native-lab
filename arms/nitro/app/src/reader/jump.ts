// R6: the contents sheet is its own route; a picked heading reaches the list on the screen under it through here.
let listener: ((section: number) => void) | undefined

export function onJump(next: (section: number) => void) {
  listener = next
  return () => {
    if (listener === next) listener = undefined
  }
}

export const jumpTo = (section: number) => listener?.(section)
