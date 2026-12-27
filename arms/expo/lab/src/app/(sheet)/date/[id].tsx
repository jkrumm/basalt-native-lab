// The card's due date, on the system's date control; Done sets it, Clear removes it.
import { DatePicker, Host } from '@expo/ui/swift-ui';
import { datePickerStyle } from '@expo/ui/swift-ui/modifiers';
import { Stack, router, useLocalSearchParams } from 'expo-router';
import { useEffect, useState } from 'react';
import { Pressable, ScrollView, Text } from 'react-native';
import { useUniwind } from 'uniwind';

import { dateOf, dayOf } from '../../../board/due';
import { askOnNextPass } from '../../../board/reminders';
import { board } from '../../../board/store';
import { react } from '../../../port';

function Action({ id, label, onPress }: { id: string; label: string; onPress: () => void }) {
  return (
    <Pressable testID={id} accessibilityRole="button" className="px-2" onPress={() => react(onPress)}>
      <Text className="text-base text-brand-brand">{label}</Text>
    </Pressable>
  );
}

export default function DueDate() {
  const id = Number(useLocalSearchParams<{ id: string }>().id);
  const card = board?.card(id);
  const { theme } = useUniwind();
  const [date, setDate] = useState(() => (card?.due ? dateOf(card.due) : new Date()));

  useEffect(() => react(), []);

  const save = (day: string | undefined) => {
    if (day) askOnNextPass();
    board?.due(id, day);
    router.back();
  };

  return (
    <ScrollView testID="date-content" contentInsetAdjustmentBehavior="automatic" contentContainerClassName="p-4">
      <Stack.Screen
        options={{
          title: card?.title ?? 'Due date',
          headerLeft: card?.due ? () => <Action id="date-clear" label="Clear" onPress={() => save(undefined)} /> : undefined,
          headerRight: () => <Action id="date-done" label="Done" onPress={() => save(dayOf(date))} />,
        }}
      />
      <Host matchContents={{ vertical: true }} colorScheme={theme.startsWith('dark') ? 'dark' : 'light'}>
        <DatePicker
          selection={date}
          displayedComponents={['date']}
          onDateChange={setDate}
          modifiers={[datePickerStyle('graphical')]}
        />
      </Host>
    </ScrollView>
  );
}
