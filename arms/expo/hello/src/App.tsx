import { useEffect, useState } from 'react';
import { Pressable, Text, View } from 'react-native';
import { Uniwind, useUniwind } from 'uniwind';
import { hello } from 'react-native-hello-core';

import './global.css';

const THEMES = ['light', 'dark', 'light-contrast', 'dark-contrast'] as const;

export default function App() {
  const { theme } = useUniwind();
  const [greeting] = useState(() => hello('iPhone'));

  useEffect(() => {
    console.log(greeting);
    console.log('themes: ' + THEMES.join(', '));
  }, [greeting]);

  useEffect(() => {
    console.log('theme: ' + theme);
  }, [theme]);

  // A console launch has no finger: step through the four themes once at start so the log shows every name.
  useEffect(() => {
    const timers = THEMES.slice(1).map((name, i) => setTimeout(() => Uniwind.setTheme(name), (i + 1) * 700));
    return () => timers.forEach(clearTimeout);
  }, []);

  const cycle = () => {
    const next = THEMES[(THEMES.indexOf(theme as (typeof THEMES)[number]) + 1) % THEMES.length];
    Uniwind.setTheme(next);
  };

  return (
    <View className="flex-1 items-center justify-center gap-6 bg-background">
      <Text className="text-xl text-foreground">{greeting}</Text>
      <Text className="text-base text-foreground">theme: {theme}</Text>
      <Pressable
        onPress={cycle}
        className="rounded-xl border border-border bg-primary px-6 py-3"
      >
        <Text className="text-base text-background">Cycle theme</Text>
      </Pressable>
    </View>
  );
}
