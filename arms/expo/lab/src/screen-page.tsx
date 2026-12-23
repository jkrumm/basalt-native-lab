// A screen until its row builds it: what the core holds for it, and the port's two signposts.
import { useFocusEffect } from 'expo-router';
import { useCallback, useRef, useState } from 'react';
import { ScrollView, Text } from 'react-native';

import type { LabScreen } from './launch';
import { port, react, ready } from './port';
import { SCREEN } from './screens';

export function ScreenPage({ screen }: { screen: LabScreen }) {
  const [text] = useState(() => (port.lab ? SCREEN[screen].summary(port.lab) : `Can’t open the lab: ${port.failure}`));
  const shown = useRef(false);

  // The first screen of a launch answers no input; every later focus answers a tab tap.
  useFocusEffect(
    useCallback(() => {
      if (launched) react();
      launched = true;
      shown.current = true;
      ready(screen);
    }, [screen]),
  );

  return (
    <ScrollView
      testID={`${screen}-content`}
      contentInsetAdjustmentBehavior="automatic"
      className="flex-1 bg-surface-canvas"
      contentContainerClassName="items-center p-6"
    >
      <Text className="text-base text-ink-ink">{text}</Text>
    </ScrollView>
  );
}

let launched = false;
