// The Board (B1 to B7); its parts are in src/board.
import { Stack, router, useFocusEffect } from 'expo-router';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { View } from 'react-native';
import { GestureDetector } from 'react-native-gesture-handler';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import type { SearchBarCommands } from 'react-native-screens';

import { Columns } from '../../../board/columns';
import { useDrag } from '../../../board/drag';
import { byEstimate, type Board } from '../../../board/model';
import { boardDrawn } from '../../../board/ready';
import { board, useBoard } from '../../../board/store';
import { HeaderButton, UndoButtons, useShakeToUndo } from '../../../board/undo';
import { HelloScreen } from '../../../lab/hello';
import { HELLO, onPortEvent, react } from '../../../port';
import { ScreenPage, useScreenSignals } from '../../../screen-page';
import { SEARCH, SchemeToggle } from '../../../screen-stack';

export default function BoardRoute() {
  if (HELLO) return <HelloScreen screen="board" />;
  return board ? <BoardScreen board={board} /> : <ScreenPage screen="board" />;
}

const openSearch = () => react(() => router.push('/search'));

function BoardScreen({ board }: { board: Board }) {
  const cards = useBoard(board, (s) => s.cards);
  const sorted = useBoard(board, (s) => s.byEstimate);
  const [query, setQuery] = useState('');
  const reveal = useBoard(board, (s) => s.reveal);
  const search = useRef<SearchBarCommands>(null);
  const bottom = useSafeAreaInsets().bottom + 8;

  // SH2: the navigation bar's search field filters the titles.
  const shown = useMemo(() => {
    const needle = query.trim().toLocaleLowerCase();
    const filtered = needle
      ? Object.fromEntries(
          Object.entries(cards).map(([id, list]) => [id, list.filter((c) => c.title.toLocaleLowerCase().includes(needle))]),
        )
      : cards;
    return Object.fromEntries(
      Object.entries(filtered).map(([id, list]) => [id, sorted.includes(Number(id)) ? byEstimate(list) : list]),
    );
  }, [cards, query, sorted]);
  const drag = useDrag(board, shown, bottom);

  // A card picked in the search sheet may be one the title filter hides: the filter goes, so the card can be shown.
  useEffect(() => {
    if (reveal === undefined || !query) return;
    search.current?.clearText();
    search.current?.cancelSearch();
    setQuery('');
  }, [reveal, query]);

  // lab.ready waits for the rows: the screen is not drawn while its columns are empty.
  const columns = useBoard(board, (s) => s.columns);
  const [laidOut, setLaidOut] = useState<ReadonlySet<number>>(new Set());
  const onLaidOut = useCallback((id: number) => setLaidOut((before) => new Set(before).add(id)), []);
  // Latched: a column that gets its first card later must not post lab.ready again.
  const drawn = useRef(false);
  drawn.current ||= boardDrawn(columns, cards, laidOut);
  useScreenSignals('board', drawn.current);
  const [visible, setVisible] = useState(false);
  useFocusEffect(
    useCallback(() => {
      setVisible(true);
      return () => setVisible(false);
    }, []),
  );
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
            ref: search,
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
          <Columns board={board} shown={shown} drag={drag} bottom={bottom} onLaidOut={onLaidOut} visible={visible && drawn.current} />
          {drag.overlay}
        </View>
      </GestureDetector>
    </>
  );
}
