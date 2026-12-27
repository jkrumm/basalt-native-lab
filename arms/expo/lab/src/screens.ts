import type { SFSymbol } from 'expo-symbols';

import type { Lab } from './core';
import type { LabScreen } from './launch';

const count = (n: number) => n.toLocaleString('en-US');

/** The screens of SH1, and Due. `summary` is what a screen shows until its row builds it. */
export const SCREEN: Record<LabScreen, { title: string; symbol: SFSymbol; summary: (lab: Lab) => string }> = {
  photos: { title: 'Photos', symbol: 'photo.on.rectangle', summary: (lab) => `${count(lab.photoCount())} photos` },
  board: {
    title: 'Board',
    symbol: 'rectangle.split.3x1',
    summary: (lab) => `${count(lab.columns().reduce((n, column) => n + lab.cards(column.id).length, 0))} cards`,
  },
  reader: { title: 'Reader', symbol: 'book', summary: (lab) => `${lab.readerChapters().length} chapters` },
  theme: { title: 'Theme', symbol: 'paintpalette', summary: () => 'Theme' },
  due: { title: 'Due', symbol: 'calendar', summary: () => 'Due' },
};
