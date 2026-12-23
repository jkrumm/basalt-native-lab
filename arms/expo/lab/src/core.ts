// The only file that imports the bridge (docs/spikes/expo.md, bridge=ubrn): a bridge switch changes this file alone.
import { Control, Core, Screen } from 'react-native-lab-core';
import type { Card, Chapter, ChapterInfo, Column, Photo, SeriesPoint } from 'react-native-lab-core';

export type { Card, Chapter, ChapterInfo, Column, Photo, SeriesPoint };

export type CoreControl = 'ballast' | 'input-delay';

export interface Lab {
  photoCount(): number;
  cataloguePage(offset: number, limit: number): Photo[];
  /** A JPEG no longer than `px` on its longer edge. A miss decodes on the calling thread. */
  thumbPath(id: string, px: number): string;
  columns(): Column[];
  cards(columnId: number): Card[];
  moveCard(id: number, toColumn: number, toPosition: number): void;
  renameCard(id: number, title: string): void;
  duplicateCard(id: number): number;
  deleteCard(id: number): void;
  setCardEstimate(id: number, estimate: number | undefined): void;
  undo(): boolean;
  redo(): boolean;
  readerChapters(): ChapterInfo[];
  readerChapter(index: number): Chapter;
  readerSeries(): SeriesPoint[];
  setControl(control: CoreControl | undefined): void;
  /** Blocks for the input-delay control, else returns at once. */
  inputDelay(): void;
}

export function openLab(paths: { database: string; dataset: string; thumbs: string }): Lab {
  const core = Core.open(paths.database, paths.dataset, paths.thumbs);
  return {
    photoCount: () => core.catalogueCount(),
    cataloguePage: (offset, limit) => core.cataloguePage(offset, limit),
    thumbPath: (id, px) => core.thumbPath(id, px),
    columns: () => core.columns(),
    cards: (columnId) => core.cards(columnId),
    moveCard: (id, toColumn, toPosition) => core.moveCard(id, toColumn, toPosition),
    renameCard: (id, title) => core.renameCard(id, title),
    duplicateCard: (id) => core.duplicateCard(id),
    deleteCard: (id) => core.deleteCard(id),
    setCardEstimate: (id, estimate) => core.setCardEstimate(id, estimate),
    undo: () => core.undo(),
    redo: () => core.redo(),
    readerChapters: () => core.readerChapters(),
    readerChapter: (index) => core.readerChapter(index),
    readerSeries: () => core.readerSeries(),
    setControl: (control) =>
      core.setControl(control === 'ballast' ? Control.Ballast : control === 'input-delay' ? Control.InputDelay : undefined),
    inputDelay: () => {
      core.inputDelay();
    },
  };
}

export { Screen };
