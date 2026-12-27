// arm-check's testability commands of the Expo arm (spec/arm-toml.md), run by headless.sh: the app's own routes rendered by
// expo-router's testing library in Node, the native modules and the core's bridge mocked, as the Tauri arm's harness mocks
// its IPC. Not part of the app and not counted by LOC.
import fs from 'node:fs';
import path from 'node:path';

import { act, fireEvent, renderRouter, screen, waitFor } from 'expo-router/testing-library';

import '@shopify/flash-list/jestSetup';


jest.mock('../lab/modules/lab-port', () => ({
  __esModule: true,
  default: {
    arguments: () => ['--lab-goto', 'board'],
    prepare: () => ({ database: '', dataset: '', thumbs: '' }),
    ready: () => {},
    typing: () => {},
    thumbPath: async () => '',
    presented: () => {},
    stall: () => {},
    listenKeys: () => {},
    log: () => {},
    addListener: () => ({ remove: () => {} }),
  },
}));

// Notifications and the date control are native: never granted, never drawn.
jest.mock('expo-notifications', () => ({
  getPermissionsAsync: async () => ({ granted: false }),
  getAllScheduledNotificationsAsync: async () => [],
  setNotificationHandler: () => {},
  addNotificationResponseReceivedListener: () => ({ remove: () => {} }),
  getLastNotificationResponse: () => null,
  clearLastNotificationResponse: () => {},
}));
jest.mock('@expo/ui/swift-ui', () => ({ Host: () => null, DatePicker: () => null }));
jest.mock('@expo/ui/swift-ui/modifiers', () => ({ datePickerStyle: () => null }));

// What `src/core.ts` calls of the generated bridge, over a small board in memory.
jest.mock(
  'react-native-lab-core',
  () => {
    const titles = ['Backlog', 'Todo', 'Doing', 'Done'];
    const cards = titles.flatMap((title, c) =>
      Array.from({ length: 5 }, (_, i) => ({
        id: c * 5 + i + 1,
        columnId: c + 1,
        position: i,
        title: `${title} card ${i + 1}`,
        body: 'A card of the headless board.',
        label: 'lab',
        estimate: i + 1,
      })),
    );
    const core = {
      columns: () => titles.map((title, c) => ({ id: c + 1, title })),
      cards: (column) => cards.filter((card) => card.columnId === column).map((card) => ({ ...card })),
      renameCard: (id, title) => {
        cards.find((card) => card.id === id).title = title;
      },
      catalogueCount: () => 0,
      cataloguePage: () => [],
      readerChapters: () => [],
      readerSeries: () => [],
      setControl: () => {},
      inputDelay: () => {},
    };
    return { Core: { open: () => core }, Control: {}, Screen: {} };
  },
  { virtual: true },
);

jest.mock('uniwind', () => ({
  useUniwind: () => ({ theme: 'light' }),
  useCSSVariable: (name) => (Array.isArray(name) ? name.map(() => '#000000') : '#000000'),
  useResolveClassNames: () => ({}),
  withUniwind: (component) => component,
  Uniwind: { setTheme: () => {}, updateCSSVariables: () => {}, currentTheme: 'light' },
}));

// Expo Router loads every route at once, and Skia and the Markdown view have no renderer in Node: the Reader's two are
// left out.
jest.mock('../lab/src/reader/chart', () => ({ SeriesChart: () => null }));
jest.mock('react-native-enriched-markdown', () => new Proxy({ __esModule: true }, { get: (target, key) => target[key] ?? (() => null) }));

const app = path.resolve(__dirname, '../lab/src/app');

/** The rendered tree as elements: host type, accessibility props, text and children. */
function element(node) {
  if (typeof node === 'string') return { text: node };
  const accessibility = Object.fromEntries(
    Object.entries(node.props).filter(
      ([key, value]) => value !== undefined && (/^(accessib|aria-)/.test(key) || ['role', 'testID', 'alt'].includes(key)),
    ),
  );
  return { type: node.type, ...accessibility, children: (node.children ?? []).map(element) };
}

function text(node, depth = 0) {
  const pad = '  '.repeat(depth);
  if (node.text !== undefined) return `${pad}"${node.text}"`;
  const name = node.testID ? ` [${node.testID}]` : '';
  const label = node.accessibilityLabel ? ` "${node.accessibilityLabel}"` : '';
  return [`${pad}${node.type}${name}${label}`, ...node.children.map((child) => text(child, depth + 1))].join('\n');
}

const roots = () => [screen.toJSON()].flat().map(element);

test('headless', async () => {
  const { LAB_VERB: verb, LAB_OUT: out } = process.env;
  await renderRouter(app, { initialUrl: '/board' });
  // The columns draw their cards once the board is laid out.
  await fireEvent(screen.getByTestId('board-content'), 'layout', { nativeEvent: { layout: { x: 0, y: 0, width: 402, height: 700 } } });
  await act(() => jest.runOnlyPendingTimers());
  await screen.findByText('Backlog card 1');

  if (verb === 'tree') fs.writeFileSync(out, `${roots().map((root) => text(root)).join('\n')}\n`);
  else if (verb === 'a11y') fs.writeFileSync(out, JSON.stringify(roots(), null, 1));
  else if (verb === 'input') {
    // Rename the first card as a user does: tap, tap again, type, end editing.
    await fireEvent.press(screen.getByTestId('board-card-1'));
    await fireEvent.press(screen.getByTestId('board-card-1'));
    const field = screen.getByTestId('board-title-input');
    await fireEvent.changeText(field, 'Renamed by script');
    await fireEvent(field, 'endEditing', { nativeEvent: { text: 'Renamed by script' } });
    await act(() => jest.runOnlyPendingTimers());
    await waitFor(() => expect(screen.getByText('Renamed by script')).toBeTruthy());
    fs.writeFileSync(out, 'renamed card 1\n');
  } else throw new Error(`headless: unknown verb ${verb}`);
  // Past jest's 5 s: the first render takes longer on a loaded host. arm-check's own 60 s bounds the command.
}, 50_000);
