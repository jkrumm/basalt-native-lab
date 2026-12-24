// T1 to T5 as rows of segments and swatches. No hooks: the screen passes the state in.
import type { ReactNode } from 'react';
import { Pressable, Text, View } from 'react-native';

import { react } from '../port';
import {
  CONTRASTS,
  DENSITIES,
  GLASS,
  SCHEMES,
  setAccent,
  setContrast,
  setDensity,
  setGlass,
  setScheme,
  type Settings,
} from './settings';
import { ACCENTS, DEFAULT_ACCENT, roleColor, type ThemeName } from './tokens';

const capitalized = (value: string) => value[0]!.toUpperCase() + value.slice(1);

function Row({ title, children }: { title: string; children: ReactNode }) {
  return (
    <View className="flex-row items-center gap-3">
      <Text className="w-20 text-sm text-ink-ink">{title}</Text>
      <View className="flex-1 flex-row gap-1">{children}</View>
    </View>
  );
}

function segments<T extends string>(id: string, values: readonly T[], selected: T, select: (value: T) => void) {
  return values.map((value) => (
    <Pressable
      key={value}
      testID={`theme-${id}-${value}`}
      accessibilityRole="button"
      accessibilityState={{ selected: value === selected }}
      className={`h-8 flex-1 items-center justify-center rounded-ctrl ${value === selected ? 'bg-brand-brand-fill' : 'bg-surface-inset'}`}
      onPress={() => react(() => select(value))}
    >
      <Text className={`text-sm ${value === selected ? 'text-brand-on-brand' : 'text-ink-ink'}`}>{capitalized(value)}</Text>
    </Pressable>
  ));
}

export function Controls({ settings, theme }: { settings: Settings; theme: ThemeName }) {
  return (
    <View className="gap-2 p-3">
      <Row title="Scheme">{segments('scheme', SCHEMES, settings.scheme, setScheme)}</Row>
      <Row title="Contrast">{segments('contrast', CONTRASTS, settings.contrast, setContrast)}</Row>
      <Row title="Accent">
        {ACCENTS.map((accent) => (
          <Pressable
            key={accent}
            testID={`theme-accent-${accent}`}
            accessibilityRole="button"
            accessibilityLabel={`Accent ${accent}`}
            accessibilityState={{ selected: accent === settings.accent }}
            className="h-8 flex-1 items-center justify-center"
            onPress={() => react(() => setAccent(accent))}
          >
            <View
              className={`size-7 rounded-full border-ink-ink ${accent === settings.accent ? 'border-2' : ''}`}
              style={{
                backgroundColor: roleColor(theme, accent === DEFAULT_ACCENT ? 'brand.brand-fill' : `accent.${accent}.brand-fill`),
              }}
            />
          </Pressable>
        ))}
      </Row>
      <View testID="theme-glass">
        <Row title="Glass">{segments('glass', GLASS, settings.glass, setGlass)}</Row>
      </View>
      <Row title="Density">{segments('density', DENSITIES, settings.density, setDensity)}</Row>
    </View>
  );
}
