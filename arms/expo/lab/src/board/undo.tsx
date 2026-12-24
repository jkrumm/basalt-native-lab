// B6: the header's undo and redo, and shake-to-undo, over the core's history.
import { useFocusEffect } from 'expo-router';
import { SymbolView, type SFSymbol } from 'expo-symbols';
import { useCallback } from 'react';
import { Alert, Pressable, View } from 'react-native';
import { useCSSVariable } from 'uniwind';

import { onPortEvent, react } from '../port';
import type { Board } from './model';

export function HeaderButton(props: { id: string; label: string; symbol: SFSymbol; onPress: () => void }) {
  const tint = useCSSVariable('--color-ink-ink');

  return (
    <Pressable
      testID={props.id}
      accessibilityRole="button"
      accessibilityLabel={props.label}
      className="size-9 items-center justify-center"
      onPress={props.onPress}
    >
      <SymbolView name={props.symbol} tintColor={String(tint)} size={20} />
    </Pressable>
  );
}

export function UndoButtons({ board }: { board: Board }) {
  return (
    <View className="flex-row">
      <HeaderButton id="board-undo" label="Undo" symbol="arrow.uturn.backward" onPress={() => react(() => board.undo())} />
      <HeaderButton id="board-redo" label="Redo" symbol="arrow.uturn.forward" onPress={() => react(() => board.redo())} />
    </View>
  );
}

/** A shake asks, as the system's own shake-to-undo does. */
export function useShakeToUndo(board: Board) {
  useFocusEffect(
    useCallback(
      () =>
        onPortEvent('onShake', () =>
          Alert.alert('Board', undefined, [
            { text: 'Undo', onPress: () => react(() => board.undo()) },
            { text: 'Redo', onPress: () => react(() => board.redo()) },
            { text: 'Cancel', style: 'cancel' },
          ]),
        ),
      [board],
    ),
  );
}
