// The Board (B1 to B7); its parts are in src/board.
import { Stack, router, useFocusEffect } from 'expo-router';
import { useCallback, useMemo, useState } from 'react';
import { View } from 'react-native';
import { GestureDetector } from 'react-native-gesture-handler';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import { Columns } from '../../../board/columns';
import { useDrag } from '../../../board/drag';
import type { Board } from '../../../board/model';
import { board, useBoard } from '../../../board/store';
import { HeaderButton, UndoButtons, useShakeToUndo } from '../../../board/undo';
import { onPortEvent, react } from '../../../port';
import { ScreenPage, useScreenSignals } from '../../../screen-page';
import { SEARCH, SchemeToggle } from '../../../screen-stack';

export default function BoardRoute() {
  return board ? <BoardScreen board={board} /> : <ScreenPage screen="board" />;
}

const openSearch = () => react(() => router.push('/search'));

function BoardScreen({ board }: { board: Board }) {
  const cards = useBoard(board, (s) => s.cards);
  const [query, setQuery] = useState('');
  const bottom = useSafeAreaInsets().bottom + 8;

  // SH2: the navigation bar's search field filters the titles.
  const shown = useMemo(() => {
    const needle = query.trim().toLocaleLowerCase();
    if (!needle) return cards;
    return Object.fromEntries(
      Object.entries(cards).map(([id, list]) => [id, list.filter((c) => c.title.toLocaleLowerCase().includes(needle))]),
    );
  }, [cards, query]);
  const drag = useDrag(board, shown, bottom);

  useScreenSignals('board');
  useShakeToUndo(board);
  // Cmd-K on a hardware keyboard.
  useFocusEffect(useCallback(() => onPortEvent('onSearchKey', openSearch), []));

  return (
    <>
      <Stack.Screen
        options={{
          // The board lays out below the bar: the drag reads positions from its own top.
          headerTransparent: false,
          headerSearchBarOptions: {
            ...SEARCH,
            onChangeText: (event) => {
              const text = event.nativeEvent.text;
              react(() => setQuery(text));
            },
          },
          headerLeft: () => <UndoButtons board={board} />,
          headerRight: () => (
            <View className="flex-row">
              <HeaderButton id="board-search" label="Search Cards" symbol="text.magnifyingglass" onPress={openSearch} />
              <SchemeToggle screen="board" />
            </View>
          ),
        }}
      />
      <GestureDetector gesture={drag.gesture}>
        <View testID="board-content" className="flex-1 bg-surface-canvas" onLayout={drag.onLayout} collapsable={false}>
          <Columns board={board} shown={shown} drag={drag} bottom={bottom} />
          {drag.overlay}
        </View>
      </GestureDetector>
    </>
  );
}
