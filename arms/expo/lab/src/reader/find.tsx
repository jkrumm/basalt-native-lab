// R5, own-drawn: the query is the navigation bar's search field (the system's, so any input method composes); this bar
// counts the matches and steps through them.
import { SymbolView, type SFSymbol } from 'expo-symbols';
import { Pressable, Text, View } from 'react-native';
import { useCSSVariable } from 'uniwind';

export function FindBar({ count, current, step }: { count: number; current: number; step: (by: 1 | -1) => void }) {
  return (
    <View testID="reader-find" className="flex-row items-center gap-2 bg-surface-raised px-4 py-1">
      <Text className="flex-1 text-base text-ink-ink-muted">{count ? `${current + 1} of ${count}` : 'No matches'}</Text>
      <Step testID="reader-find-previous" symbol="chevron.up" label="Find Previous" onPress={() => step(-1)} />
      <Step testID="reader-find-next" symbol="chevron.down" label="Find Next" onPress={() => step(1)} />
    </View>
  );
}

function Step({ testID, symbol, label, onPress }: { testID: string; symbol: SFSymbol; label: string; onPress: () => void }) {
  const tint = String(useCSSVariable('--color-ink-ink'));
  return (
    <Pressable
      testID={testID}
      accessibilityRole="button"
      accessibilityLabel={label}
      className="size-9 items-center justify-center"
      onPress={onPress}
    >
      <SymbolView name={symbol} tintColor={tint} size={20} />
    </Pressable>
  );
}
