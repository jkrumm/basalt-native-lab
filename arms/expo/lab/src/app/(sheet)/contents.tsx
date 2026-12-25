// R6: the level 1 and 2 headings in the detail sheet; a row closes it and jumps the Reader there.
import { Stack, useRouter } from 'expo-router';
import { useEffect, useState } from 'react';
import { FlatList, Pressable, Text } from 'react-native';

import { port, react } from '../../port';
import { jumpTo } from '../../reader/jump';
import { cutFences, headings } from '../../reader/text';

export default function Contents() {
  const router = useRouter();
  const [rows] = useState(() => {
    const lab = port.lab;
    return lab ? headings(lab.readerChapters().map((_, index) => cutFences(lab.readerChapter(index).text))) : [];
  });

  useEffect(() => react(), []);

  return (
    <>
      <Stack.Screen options={{ title: 'Contents' }} />
      <FlatList
        testID="contents-list"
        contentInsetAdjustmentBehavior="automatic"
        className="flex-1 bg-surface-canvas"
        data={rows}
        keyExtractor={(_, index) => String(index)}
        renderItem={({ item, index }) => (
          <Pressable
            testID={`contents-${index}`}
            accessibilityRole="button"
            className={item.level === 1 ? 'px-4 py-3' : 'py-2 pl-8 pr-4'}
            // The Reader's return to focus is the reaction.
            onPress={() => {
              router.back();
              jumpTo(item);
            }}
          >
            <Text className={item.level === 1 ? 'text-base text-ink-ink' : 'text-base text-ink-ink-muted'}>{item.title}</Text>
          </Pressable>
        )}
      />
    </>
  );
}
