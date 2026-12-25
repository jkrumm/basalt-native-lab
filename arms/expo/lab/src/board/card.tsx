// One card: a tap selects, a tap on the selected card edits the title (B3), a long press opens its menu (B5, in drag.tsx).
import { memo } from 'react';
import { ActionSheetIOS, Pressable, StyleSheet, Text, TextInput, View } from 'react-native';
import Animated from 'react-native-reanimated';

import type { Card } from '../core';
import { SELECT_ENTER, SELECT_EXIT } from '../photos/motion';
import { react } from '../port';
import { CARD, ROW } from './geometry';
import type { Board } from './model';
import { useBoard } from './store';

/** B5, drawn by the arm (spec/PARITY.md): the native context menu does not open over a card in a recycled list cell. */
export function showCardMenu(board: Board, card: Card) {
  const moves = board.get().columns.filter((column) => column.id !== card.columnId);
  const actions = [
    ...moves.map((column) => ({
      label: `Move to ${column.title}`,
      run: () => board.move(card.id, column.id, Number.MAX_SAFE_INTEGER),
    })),
    { label: 'Duplicate', run: () => board.duplicate(card.id) },
    { label: 'Delete', run: () => board.remove(card.id) },
  ];
  react(() =>
    ActionSheetIOS.showActionSheetWithOptions(
      {
        title: card.title,
        options: [...actions.map((a) => a.label), 'Cancel'],
        destructiveButtonIndex: actions.length - 1,
        cancelButtonIndex: actions.length,
      },
      (index) => {
        const action = actions[index];
        if (action) react(action.run);
      },
    ),
  );
}

const ESTIMATES = Array.from({ length: 14 }, (_, value) => value);

/** The estimate as a sheet from its badge: a typed field would fight the title's for focus. */
export function showEstimateMenu(board: Board, card: Card) {
  const options = [...ESTIMATES.map(String), 'No estimate', 'Cancel'];
  react(() =>
    ActionSheetIOS.showActionSheetWithOptions(
      { title: `Estimate: ${card.title}`, options, cancelButtonIndex: options.length - 1 },
      (index) => {
        if (index < options.length - 1) react(() => board.estimate(card.id, ESTIMATES[index]));
      },
    ),
  );
}

export function CardFace({
  card,
  selected,
  children,
  onEstimate,
}: {
  card: Card;
  selected?: boolean;
  children?: React.ReactNode;
  onEstimate?: () => void;
}) {
  return (
    <View
      className="gap-1 rounded-xl border-2 border-transparent bg-surface-card p-2"
      style={{ height: CARD }}
    >
      {children ?? (
        <Text className="text-base font-medium text-ink-ink" numberOfLines={1}>
          {card.title}
        </Text>
      )}
      <Text className="text-sm text-ink-ink-muted" numberOfLines={2}>
        {card.body}
      </Text>
      <View className="flex-row items-center gap-1">
        <Text className="self-start rounded bg-surface-inset px-1.5 text-xs text-ink-ink-muted">{card.label}</Text>
        <Pressable
          testID={`board-estimate-${card.id}`}
          accessibilityRole="button"
          accessibilityLabel="Estimate"
          className="rounded bg-surface-inset px-1.5"
          onPress={onEstimate}
        >
          <Text className="text-xs text-ink-ink-muted">{card.estimate ?? '-'}</Text>
        </Pressable>
      </View>
      {/* SH6: the mark springs in and out with the selection. */}
      {selected ? (
        <Animated.View pointerEvents="none" entering={SELECT_ENTER} exiting={SELECT_EXIT} style={[StyleSheet.absoluteFill, { margin: -2 }]}>
          <View className="flex-1 rounded-xl border-2 border-brand-brand" />
        </Animated.View>
      ) : null}
    </View>
  );
}

/**
 * The field keeps its own text (`defaultValue`, commit on end of editing): a controlled re-render would end an IME
 * composition. A keystroke is stamped by the module where the system draws it, which finds this field by its testID.
 */
function TitleInput({ board, card }: { board: Board; card: Card }) {
  return (
    <TextInput
      testID="board-title-input"
      className="h-6 p-0 text-base font-medium text-ink-ink"
      defaultValue={card.title}
      autoFocus
      returnKeyType="done"
      onEndEditing={(event) => {
        const text = event.nativeEvent.text;
        react(() => board.commit(card.id, text));
      }}
    />
  );
}

export const CardRow = memo(function CardRow({ board, card }: { board: Board; card: Card }) {
  const selected = useBoard(board, (s) => s.selected === card.id);
  const editing = useBoard(board, (s) => s.editing === card.id);

  return (
    <View className="px-1.5" style={{ height: ROW }}>
      <Pressable
        testID={`board-card-${card.id}`}
        accessible={!editing}
        accessibilityRole="button"
        accessibilityState={{ selected }}
        accessibilityActions={[{ name: 'menu', label: 'Card Actions' }]}
        onAccessibilityAction={() => showCardMenu(board, card)}
        onPress={() => react(() => board.tap(card.id))}
      >
        <CardFace card={card} selected={selected} onEstimate={() => showEstimateMenu(board, card)}>
          {editing ? <TitleInput key={card.id} board={board} card={card} /> : undefined}
        </CardFace>
      </Pressable>
    </View>
  );
});
