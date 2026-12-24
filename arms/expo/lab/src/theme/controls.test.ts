// Each control calls the Uniwind function it owns, with the theme or variables it picks.
import { beforeEach, describe, expect, mock, test } from 'bun:test';
import type { ReactElement, ReactNode } from 'react';

const setTheme = mock();
const updateCSSVariables = mock();
let system: 'light' | 'dark' = 'light';
const setColorScheme = mock();

mock.module('uniwind', () => ({ Uniwind: { setTheme, updateCSSVariables } }));
mock.module('react-native', () => ({
  View: 'View',
  Text: 'Text',
  Pressable: 'Pressable',
  Appearance: { setColorScheme, getColorScheme: () => system, addChangeListener: mock() },
  AccessibilityInfo: { isDarkerSystemColorsEnabled: async () => false, addEventListener: mock() },
}));
mock.module('../port', () => ({ react: (reaction: () => void) => reaction() }));

const { Controls } = await import('./controls');
const settings = await import('./settings');
const { ACCENTS, ROLES, SPACING, THEMES } = await import('./tokens');

type Props = { testID?: string; onPress?: () => void; children?: ReactNode };

/** Every element with a testID, function components rendered by calling them. */
function collect(node: ReactNode, found = new Map<string, Props>()) {
  if (Array.isArray(node)) node.forEach((child) => collect(child, found));
  else if (node && typeof node === 'object' && 'props' in node) {
    const { type, props } = node as ReactElement<Props>;
    if (typeof type === 'function') collect((type as (props: Props) => ReactNode)(props), found);
    else {
      if (props.testID) found.set(props.testID, props);
      collect(props.children, found);
    }
  }
  return found;
}

const press = (testID: string) => {
  const control = collect(Controls({ settings: settings.getSettings(), theme: 'light' })).get(testID);
  if (!control?.onPress) throw new Error(`no control ${testID}`);
  control.onPress();
};

beforeEach(() => {
  system = 'light';
  settings.setSystemContrast(false);
  press('theme-scheme-system');
  press('theme-contrast-system');
  setTheme.mockClear();
  updateCSSVariables.mockClear();
  setColorScheme.mockClear();
});

describe('scheme and contrast', () => {
  test('a scheme without contrast is Uniwind’s own theme', () => {
    for (const scheme of ['light', 'dark', 'system']) {
      press(`theme-scheme-${scheme}`);
      expect(setTheme).toHaveBeenLastCalledWith(scheme);
    }
  });

  test('contrast on picks the contrast theme of the scheme and keeps the bars on it', () => {
    press('theme-scheme-dark');
    press('theme-contrast-on');
    expect(setTheme).toHaveBeenLastCalledWith('dark-contrast');
    expect(setColorScheme).toHaveBeenLastCalledWith('dark');
    press('theme-scheme-light');
    expect(setTheme).toHaveBeenLastCalledWith('light-contrast');
    press('theme-contrast-off');
    expect(setTheme).toHaveBeenLastCalledWith('light');
  });

  test('contrast on with the system scheme follows the system', () => {
    system = 'dark';
    press('theme-contrast-on');
    expect(setTheme).toHaveBeenLastCalledWith('dark-contrast');
    expect(setColorScheme).toHaveBeenLastCalledWith('auto');
  });

  test('follow reads the system’s Increase Contrast', () => {
    settings.setSystemContrast(true);
    expect(setTheme).toHaveBeenLastCalledWith('light-contrast');
    press('theme-contrast-off');
    settings.setSystemContrast(true);
    expect(setTheme).toHaveBeenLastCalledWith('system');
    press('theme-contrast-system');
    expect(setTheme).toHaveBeenLastCalledWith('light-contrast');
  });
});

describe('accent, glass and density', () => {
  test('an accent sets the preset’s variables in all four themes, the default restores them', () => {
    press('theme-accent-violet');
    expect(updateCSSVariables.mock.calls.map(([theme]) => theme)).toEqual([...THEMES]);
    expect(updateCSSVariables.mock.calls[0]![1]).toMatchObject({
      '--color-brand-brand-fill': '#8856d2',
      '--color-status-info': '#7343bd',
    });
    updateCSSVariables.mockClear();
    press('theme-accent-blue');
    expect(updateCSSVariables.mock.calls[0]![1]).toMatchObject({
      '--color-brand-brand-fill': '#4374a6',
      '--color-status-info': '#2c6192',
    });
    expect(ACCENTS).toEqual(['blue', 'violet', 'rose', 'orange', 'green', 'teal']);
  });

  test('glass is the screen’s own state', () => {
    press('theme-glass-solid');
    expect(settings.getSettings().glass).toBe('solid');
    press('theme-glass-on');
    expect(settings.getSettings().glass).toBe('on');
    expect(setTheme).not.toHaveBeenCalled();
    expect(updateCSSVariables).not.toHaveBeenCalled();
  });

  test('density sets the spacing unit in all four themes', () => {
    press('theme-density-compact');
    expect(updateCSSVariables.mock.calls).toEqual(THEMES.map((theme) => [theme, { '--spacing': SPACING.compact }]));
    press('theme-density-regular');
    expect(updateCSSVariables).toHaveBeenLastCalledWith('dark-contrast', { '--spacing': 4 });
  });
});

test('the preview lists every role and no accent preset', () => {
  expect(ROLES).toContain('surface.canvas');
  expect(ROLES.filter((role) => role.startsWith('accent.'))).toEqual([]);
  expect(ROLES).toHaveLength(29);
});
