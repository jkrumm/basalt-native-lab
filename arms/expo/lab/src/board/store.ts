// One board for the tab and the search sheet, over the lab the port opened.
import { useSyncExternalStore } from 'react';

import { port } from '../port';
import { createBoard, type Board, type BoardState } from './model';

/** Missing when the lab failed to open or its board could not be read; the screen then shows why. */
export const board: Board | undefined = port.lab && createBoard(port.lab);

export function useBoard<T>(of: Board, select: (state: BoardState) => T): T {
  return useSyncExternalStore(of.subscribe, () => select(of.get()));
}
