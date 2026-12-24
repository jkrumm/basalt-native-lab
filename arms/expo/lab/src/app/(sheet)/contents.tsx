// R6: the chapter headings in the detail sheet; a row closes it and jumps the Reader there.
import { Stack, useRouter } from 'expo-router';
import { useEffect, useState } from 'react';
import { FlatList, Pressable, Text } from 'react-native';

import { port, react } from '../../port';
import { jumpTo } from '../../reader/jump';

export default function Contents() {
  const router = useRouter();
  const [chapters] = useState(() => port.lab?.readerChapters() ?? []);

  useEffect(() => react(), []);

  return (
    <>
      <Stack.Screen options={{ title: 'Contents' }} />
      <FlatList
        testID="contents-list"
        contentInsetAdjustmentBehavior="automatic"
        className="flex-1 bg-surface-canvas"
        data={chapters}
        keyExtractor={(_, index) => String(index)}
        renderItem={({ item, index }) => (
          <Pressable
            testID={`contents-${index}`}
            accessibilityRole="button"
            className="px-4 py-3"
            // The Reader's return to focus is the reaction.
            onPress={() => {
              router.back();
              jumpTo(index);
            }}
          >
            <Text className="text-base text-ink-ink">{item.title.replaceAll('`', '')}</Text>
          </Pressable>
        )}
      />
    </>
  );
}
