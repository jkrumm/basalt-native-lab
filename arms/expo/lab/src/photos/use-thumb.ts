import { useEffect, useReducer } from 'react';

import { thumbs } from './catalogue';

/**
 * A photo's thumbnail URI: at once when it was resolved before, else when the core answers. The answer is looked up by
 * photo and size, so a recycled cell cannot show the photo it held before.
 */
export function useThumb(id: string, px: number, visible?: () => boolean): string | undefined {
  const [, answered] = useReducer((count: number) => count + 1, 0);

  useEffect(() => {
    if (thumbs.peek(id, px) !== undefined) return;
    return thumbs.request(id, px, answered, visible);
    // `visible` is read when the request is picked, not a reason to ask again.
  }, [id, px]);

  return thumbs.peek(id, px);
}
