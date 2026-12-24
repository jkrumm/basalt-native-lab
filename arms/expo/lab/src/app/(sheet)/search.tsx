// B4: a field and the best matching cards. Return picks the first one.
import { FlashList } from '@shopify/flash-list';
import { Stack, router } from 'expo-router';
import { useEffect, useMemo, useState } from 'react';
import { Pressable, Text, TextInput, View } from 'react-native';

import type { Card } from '../../core';
import { searchCards } from '../../board/search';
import { board } from '../../board/store';
import { react } from '../../port';

const LIMIT = 20;

export default function Search() {
  const [query, setQuery] = useState('');
  const { columns, cards } = useMemo(() => {
    const state = board?.get();
    return { columns: state?.columns ?? [], cards: state?.columns.flatMap((c) => state.cards[c.id] ?? []) ?? [] };
  }, []);
  const results = searchCards(query, cards, LIMIT);

  useEffect(() => react(), []);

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
