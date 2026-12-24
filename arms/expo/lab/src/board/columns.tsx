// B1: the four columns as a horizontally paged scroller, each a virtualized list.
import { FlashList } from '@shopify/flash-list';
import { useEffect } from 'react';
import { ScrollView, Text, View } from 'react-native';

import type { Card } from '../core';
import { CardRow } from './card';
import type { Drag } from './drag';
import { HEADER, PER_PAGE } from './geometry';
import type { Board } from './model';
import { useBoard } from './store';

export function Columns({ board, shown, drag, bottom }: { board: Board; shown: Record<number, Card[]>; drag: Drag; bottom: number }) {
  const columns = useBoard(board, (s) => s.columns);
  const reveal = useBoard(board, (s) => s.reveal);
  const { pager, lists, scroll, width } = drag;

  // A card picked in the search sheet: page to its column and scroll to it.
  useEffect(() => {
    if (reveal === undefined || !width) return;
    for (const [index, column] of columns.entries()) {
      const row = shown[column.id]?.findIndex((c) => c.id === reveal) ?? -1;
      if (row < 0) continue;
      pager.current?.scrollTo({ x: Math.floor(index / PER_PAGE) * PER_PAGE * width });
      lists.current[index]?.scrollToIndex({ index: row, viewPosition: 0.3, animated: true });
      board.reveal(undefined);
    }
  }, [reveal, width, board, columns, shown, pager, lists]);

  return (
    <ScrollView
      ref={pager}
      horizontal
      pagingEnabled
      showsHorizontalScrollIndicator={false}
      scrollEventThrottle={16}
      onScroll={(event) => (scroll.x = event.nativeEvent.contentOffset.x)}
    >
      {columns.map((column, index) => (
        <View key={column.id} testID={`board-column-${column.id}`} style={{ width }}>
          <View className="flex-row items-center justify-between px-3" style={{ height: HEADER }}>
            <Text className="text-base font-semibold text-ink-ink">{column.title}</Text>
            <Text className="text-sm text-ink-ink-muted">{shown[column.id]?.length ?? 0}</Text>
          </View>
          {width > 0 && (
            <FlashList
              ref={(list) => void (lists.current[index] = list)}
              data={shown[column.id]}
              // A card put at the top must show, not be scrolled past to keep the old rows in place.
              maintainVisibleContentPosition={{ disabled: true }}
              keyExtractor={(card) => String(card.id)}
              renderItem={({ item }) => <CardRow board={board} card={item} />}
              onScroll={(event) => (scroll.y[index] = event.nativeEvent.contentOffset.y)}
              scrollEventThrottle={16}
              contentInsetAdjustmentBehavior="never"
              contentContainerStyle={{ paddingBottom: bottom }}
              automaticallyAdjustKeyboardInsets
              keyboardDismissMode="on-drag"
              keyboardShouldPersistTaps="handled"
            />
          )}
        </View>
      ))}
    </ScrollView>
  );
}
