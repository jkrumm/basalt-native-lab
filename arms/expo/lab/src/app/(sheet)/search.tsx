// B4: a field and the best matching cards. Return picks the first one.
import { FlashList } from '@shopify/flash-list';
import { Stack, router } from 'expo-router';
import { useEffect, useMemo, useState } from 'react';
import { Pressable, Text, TextInput, View } from 'react-native';

import type { Card } from '../../core';
import { offered, type Choice, type Item } from '../../board/actions';
import { hostOf, showSheet } from '../../board/menu';
import { searchCards } from '../../board/search';
import { board } from '../../board/store';
import { react } from '../../port';

const LIMIT = 20;

function Actions({ title, items }: { title: string; items: Item[] }) {
  return (
    <View className="border-b border-surface-inset pb-2">
      <Text className="text-xs text-ink-ink-muted" numberOfLines={1}>
        {title}
      </Text>
      {items.map((item) => (
        <Pressable
          key={item.label}
          testID={`search-action-${item.id}`}
          accessibilityRole="button"
          className="py-2"
          onPress={() => react(item.run)}
        >
          <Text className={item.destructive ? 'text-base text-status-bad' : 'text-base text-brand-brand'}>{item.label}</Text>
        </Pressable>
      ))}
    </View>
  );
}

export default function Search() {
  const [query, setQuery] = useState('');
  const { columns, cards } = useMemo(() => {
    const state = board?.get();
    return { columns: state?.columns ?? [], cards: state?.columns.flatMap((c) => state.cards[c.id] ?? []) ?? [] };
  }, []);
  const results = searchCards(query, cards, LIMIT);

  useEffect(() => react(), []);

  // The palette: the declared actions of the selected card, above the matches.
  const selected = board?.get().selected;
  const card = selected === undefined ? undefined : board?.card(selected);
  const actions =
    board && card
      ? offered(
          { board, card },
          {
            ...hostOf({ board }),
            // The field takes the focus on the Board, so the Board has to show the card.
            rename: (id) => {
              board!.reveal(id);
              board!.edit(id);
            },
            pickDue: (id) => router.replace(`/date/${id}`),
            choose: (title: string, choices: Choice[]) => showSheet(title, choices),
          },
          undefined,
          () => router.back(),
        ).filter((a) => a.label.toLocaleLowerCase().includes(query.trim().toLocaleLowerCase()))
      : [];

  const pick = (card: Card) =>
    react(() => {
      board?.reveal(card.id);
      router.back();
    });

  return (
    <View testID="search-content" className="flex-1 gap-2 p-4">
      <Stack.Screen options={{ title: 'Search Cards', headerTransparent: false }} />
      <TextInput
        testID="search-input"
        className="rounded-lg bg-surface-field p-3 text-base text-ink-ink"
        placeholder="Search cards"
        autoFocus
        autoCorrect={false}
        returnKeyType="go"
        onChangeText={(text) => react(() => setQuery(text))}
        onSubmitEditing={() => results[0] && pick(results[0])}
      />
      <FlashList
        ListHeaderComponent={card && actions.length ? <Actions title={card.title} items={actions} /> : null}
        data={results}
        maintainVisibleContentPosition={{ disabled: true }}
        keyExtractor={(card) => String(card.id)}
        keyboardShouldPersistTaps="handled"
        renderItem={({ item }) => (
          <Pressable
            testID={`search-card-${item.id}`}
            accessibilityRole="button"
            className="flex-row justify-between gap-3 py-3"
            onPress={() => pick(item)}
          >
            <Text className="flex-1 text-base text-ink-ink" numberOfLines={1}>
              {item.title}
            </Text>
            <Text className="text-base text-ink-ink-muted">{columns.find((c) => c.id === item.columnId)?.title}</Text>
          </Pressable>
        )}
      />
    </View>
  );
}
