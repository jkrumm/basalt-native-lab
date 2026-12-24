// T1 to T5: the five choices of this launch, and every Uniwind call they make.
import { AccessibilityInfo, Appearance } from 'react-native';
import { Uniwind } from 'uniwind';

import { accentVariables, DEFAULT_ACCENT, SPACING, THEMES } from './tokens';

export const SCHEMES = ['light', 'dark', 'system'] as const;
export const CONTRASTS = ['on', 'off', 'system'] as const;
export const GLASS = ['on', 'solid'] as const;
export const DENSITIES = ['compact', 'regular'] as const;

export interface Settings {
  scheme: (typeof SCHEMES)[number];
  contrast: (typeof CONTRASTS)[number];
  accent: string;
  glass: (typeof GLASS)[number];
  density: (typeof DENSITIES)[number];
}

export const INITIAL: Settings = { scheme: 'system', contrast: 'system', accent: DEFAULT_ACCENT, glass: 'on', density: 'regular' };

let settings = INITIAL;
/** The system's Increase Contrast setting. */
let systemContrast = false;
const listeners = new Set<() => void>();

export const getSettings = () => settings;
export const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

function change(next: Partial<Settings>) {
  settings = { ...settings, ...next };
  listeners.forEach((listener) => listener());
}

/** T1 and T2 together pick one of the four themes. */
function applyTheme() {
  const { scheme, contrast } = settings;
  const increased = contrast === 'system' ? systemContrast : contrast === 'on';
  // Without contrast, Uniwind's own themes do it all, system included.
  if (!increased) return Uniwind.setTheme(scheme);
  const appearance = scheme === 'system' ? 'auto' : scheme;
  Appearance.setColorScheme(appearance);
  const dark = scheme === 'system' ? Appearance.getColorScheme() === 'dark' : scheme === 'dark';
  Uniwind.setTheme(dark ? 'dark-contrast' : 'light-contrast');
  // Uniwind hands a custom theme back to the system's scheme; the bars and system controls follow the chosen one.
  Appearance.setColorScheme(appearance);
}

export function setScheme(scheme: Settings['scheme']) {
  change({ scheme });
  applyTheme();
}

export function setContrast(contrast: Settings['contrast']) {
  change({ contrast });
  applyTheme();
}

export function setSystemContrast(increased: boolean) {
  systemContrast = increased;
  if (settings.contrast === 'system') applyTheme();
}

/** T3: the variables live per theme, so all four get the preset. */
export function setAccent(accent: string) {
  change({ accent });
  for (const theme of THEMES) Uniwind.updateCSSVariables(theme, accentVariables(theme, accent));
}

/** T4: no Uniwind call, the views that float read it. */
export function setGlass(glass: Settings['glass']) {
  change({ glass });
}

/** T5: every spacing utility is a multiple of `--spacing`. */
export function setDensity(density: Settings['density']) {
  change({ density });
  for (const theme of THEMES) Uniwind.updateCSSVariables(theme, { '--spacing': SPACING[density] });
}

/** Follows the system while a choice says so; called once, at launch. */
export function watchSystem() {
  void AccessibilityInfo.isDarkerSystemColorsEnabled().then((increased) => {
    if (increased) setSystemContrast(true);
  });
  AccessibilityInfo.addEventListener('darkerSystemColorsChanged', setSystemContrast);
  // A contrast theme is no adaptive one, so a system scheme change has to pick the other one here.
  Appearance.addChangeListener(() => {
    const { scheme, contrast } = settings;
    if (scheme === 'system' && (contrast === 'on' || (contrast === 'system' && systemContrast))) applyTheme();
  });
}
