// SPEC R1 to R6: the chart, then the chapters as the rows of one list; find and contents drive it.
import { FlashList, type FlashListRef } from '@shopify/flash-list';
import { Stack, useRouter } from 'expo-router';
import { useHeaderHeight } from 'expo-router/react-navigation';
import { SymbolView } from 'expo-symbols';
import { useEffect, useMemo, useRef, useState } from 'react';
import { Pressable, View } from 'react-native';
import { useCSSVariable } from 'uniwind';

import type { Lab } from '../../../core';
import { HelloScreen } from '../../../lab/hello';
import { HELLO, port, react } from '../../../port';
import { SeriesChart } from '../../../reader/chart';
import { Chapter, useMarkdownStyle } from '../../../reader/document';
import { FindBar } from '../../../reader/find';
import { onJump } from '../../../reader/jump';
import { parseSeries } from '../../../reader/series';
import { cutFences, findMatches, plainText, type Match } from '../../../reader/text';
import { ScreenPage, useScreenSignals } from '../../../screen-page';

export default function Reader() {
  if (HELLO) return <HelloScreen screen="reader" />;
  // A lab that failed to open says so, as on every screen.
  return port.lab ? <Document lab={port.lab} /> : <ScreenPage screen="reader" />;
}

function Document({ lab }: { lab: Lab }) {
  const router = useRouter();
  const header = useHeaderHeight();
  const tint = String(useCSSVariable('--color-ink-ink'));
  const markdownStyle = useMarkdownStyle();
  const list = useRef<FlashListRef<string>>(null);
  const [{ chapters, days }] = useState(() => ({
    chapters: lab.readerChapters().map((_, index) => cutFences(lab.readerChapter(index).text)),
    days: parseSeries(lab.readerSeries()),
  }));
  const texts = useMemo(() => chapters.map(plainText), [chapters]);
  const [query, setQuery] = useState('');
  const matches = useMemo(() => findMatches(texts, query), [texts, query]);
  const [current, setCurrent] = useState(0);
  const [drawn, setDrawn] = useState(false);
  useScreenSignals('reader', drawn);

  // The list runs under the navigation bar, so a row's top belongs below it. Twice: a far row's height is known only once it
  // is laid out, and `at` is a fraction of it.
  const show = async ({ chapter, at }: Match, inset: number) => {
    await list.current?.scrollToIndex({ index: chapter, animated: false, viewOffset: -inset });
    const height = list.current?.getLayout(chapter)?.height;
    if (height && at > 0) {
      await list.current?.scrollToIndex({ index: chapter, animated: false, viewOffset: height * at - inset - 80 });
    }
  };

  useEffect(() => onJump((chapter) => void show({ chapter, at: 0 }, query ? 0 : header)), [query, header]);

  const search = (next: string) =>
    react(() => {
      setQuery(next);
      setCurrent(0);
      const first = findMatches(texts, next)[0];
      // With a query the list starts under the find bar, so nothing covers its top.
      if (first) void show(first, 0);
    });
  const step = (by: 1 | -1) =>
    react(() => {
      if (!matches.length) return;
      const next = (current + by + matches.length) % matches.length;
      setCurrent(next);
      void show(matches[next]!, 0);
    });

  return (
    <View className="flex-1 bg-surface-canvas">
      <Stack.Screen
        options={{
          headerSearchBarOptions: {
            placement: 'stacked',
            hideWhenScrolling: false,
            autoCapitalize: 'none',
            onChangeText: (event) => search(event.nativeEvent.text),
            onSearchButtonPress: () => step(1),
            onCancelButtonPress: () => search(''),
          },
          headerLeft: () => (
            <Pressable
              testID="reader-contents"
              accessibilityRole="button"
              accessibilityLabel="Table of Contents"
              className="size-9 items-center justify-center"
              // The sheet's mount is the reaction.
              onPress={() => router.push('/contents')}
            >
              <SymbolView name="list.bullet" tintColor={tint} size={22} />
            </Pressable>
          ),
        }}
      />
      {query ? (
        <View style={{ paddingTop: header }}>
          <FindBar count={matches.length} current={current} step={step} />
        </View>
      ) : null}
      <FlashList
        ref={list}
        testID="reader-list"
        contentInsetAdjustmentBehavior={query ? 'never' : 'automatic'}
        keyboardDismissMode="on-drag"
        data={chapters}
        extraData={markdownStyle}
        keyExtractor={(_, index) => String(index)}
        ListHeaderComponent={<SeriesChart days={days} />}
        renderItem={({ item, index }) => (
          <Chapter markdown={item} markdownStyle={markdownStyle} onDrawn={index === 0 ? () => setDrawn(true) : undefined} />
        )}
      />
    </View>
  );
}
