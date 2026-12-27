// The Due screen: every dated card under its group (src/board/due.ts). A row opens the Board at its card.
import { FlashList } from '@shopify/flash-list';
import { Stack, router, useFocusEffect } from 'expo-router';
import { useCallback, useState } from 'react';
import { Pressable, Text, View } from 'react-native';

import { dayOf, dueGroups, dueLabel } from '../../../board/due';
import type { Board } from '../../../board/model';
import { board, useBoard } from '../../../board/store';
import type { Card } from '../../../core';
import { HelloScreen } from '../../../lab/hello';
import { HELLO, react } from '../../../port';
import { ScreenPage, useScreenSignals } from '../../../screen-page';
import { SEARCH } from '../../../screen-stack';

export default function DueRoute() {
  if (HELLO) return <HelloScreen screen="due" />;
  return board ? <DueScreen board={board} /> : <ScreenPage screen="due" />;
}

function DueScreen({ board }: { board: Board }) {
  const cards = useBoard(board, (s) => s.cards);
  const columns = useBoard(board, (s) => s.columns);
  const [query, setQuery] = useState('');
  // Read again on every visit: the day may have turned.
  const [today, setToday] = useState(() => dayOf(new Date()));
  useFocusEffect(useCallback(() => setToday(dayOf(new Date())), []));
  useScreenSignals('due');

  const needle = query.trim().toLocaleLowerCase();
  const all = columns.flatMap((c) => cards[c.id] ?? []);
  const groups = dueGroups(needle ? all.filter((c) => c.title.toLocaleLowerCase().includes(needle)) : all, today);
  const rows = groups.flatMap((g): (string | (Card & { due: string }))[] => [g.title, ...(g.cards as (Card & { due: string })[])]);

  const open = (id: number) =>
    react(() => {
      board.reveal(id);
      router.navigate('/board');
    });

  return (
    <>
      <Stack.Screen
        options={{
          headerSearchBarOptions: {
            ...SEARCH,
            onChangeText: (event) => {
              const text = event.nativeEvent.text;
              react(() => setQuery(text));
            },
          },
        }}
      />
      <FlashList
        testID="due-content"
        contentInsetAdjustmentBehavior="automatic"
        data={rows}
        maintainVisibleContentPosition={{ disabled: true }}
        keyExtractor={(row) => (typeof row === 'string' ? row : String(row.id))}
        getItemType={(row) => (typeof row === 'string' ? 'group' : 'card')}
        ListEmptyComponent={
          <Text className="p-6 text-center text-base text-ink-ink-muted">
            {needle ? 'No dated card matches' : 'No cards have a due date'}
          </Text>
        }
        renderItem={({ item }) =>
          typeof item === 'string' ? (
            <Text accessibilityRole="header" className="bg-surface-canvas px-4 pb-1 pt-4 text-base font-semibold text-ink-ink">
              {item}
            </Text>
          ) : (
            <Pressable
              testID={`due-card-${item.id}`}
              accessibilityRole="button"
              className="flex-row justify-between gap-3 px-4 py-3"
              onPress={() => open(item.id)}
            >
              <Text className="flex-1 text-base text-ink-ink" numberOfLines={1}>
                {item.title}
              </Text>
              <View>
                <Text className={item.due < today ? 'text-base text-status-bad' : 'text-base text-ink-ink-muted'}>
                  {dueLabel(item.due)}
                </Text>
              </View>
            </Pressable>
          )
        }
      />
    </>
  );
}
