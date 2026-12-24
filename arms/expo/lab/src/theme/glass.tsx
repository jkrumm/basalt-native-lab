// T4: the floating panel, Liquid Glass or the raised surface.
import { GlassView } from 'expo-glass-effect';
import type { ReactNode } from 'react';
import { View } from 'react-native';
import { useUniwind } from 'uniwind';

import { RADIUS_CARD } from './tokens';

const SHAPE = { borderRadius: RADIUS_CARD, overflow: 'hidden' } as const;

export function GlassPanel({ solid, children }: { solid: boolean; children: ReactNode }) {
  const { theme } = useUniwind();

  if (solid) {
    return (
      <View className="bg-surface-raised" style={SHAPE}>
        {children}
      </View>
    );
  }
  return (
    <GlassView colorScheme={theme.startsWith('dark') ? 'dark' : 'light'} style={SHAPE}>
      {children}
    </GlassView>
  );
}
