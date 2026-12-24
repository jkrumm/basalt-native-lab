// SH2: each tab's own navigation bar, with a search field and the scheme toggle.
import { Stack } from 'expo-router';
import { SymbolView } from 'expo-symbols';
import { Pressable } from 'react-native';
import { useCSSVariable, useUniwind } from 'uniwind';

import type { LabScreen } from './launch';
import { react } from './port';
import { SCREEN } from './screens';
import { setScheme } from './theme/settings';

export function SchemeToggle({ screen }: { screen: LabScreen }) {
  const { theme } = useUniwind();
  const tint = useCSSVariable('--color-ink-ink');

  return (
    <Pressable
      testID={`${screen}-scheme`}
      accessibilityRole="button"
      accessibilityLabel="Toggle Color Scheme"
      className="size-9 items-center justify-center"
      onPress={() => react(() => setScheme(theme.startsWith('dark') ? 'light' : 'dark'))}
    >
      <SymbolView name="circle.lefthalf.filled" tintColor={String(tint)} size={22} />
    </Pressable>
  );
}

export const SEARCH = { placement: 'stacked', hideWhenScrolling: false } as const;

export function ScreenStack({ screen }: { screen: LabScreen }) {
  return (
    <Stack>
      <Stack.Screen
        name="index"
        options={{
          title: SCREEN[screen].title,
          headerSearchBarOptions: SEARCH,
          headerRight: () => <SchemeToggle screen={screen} />,
        }}
      />
    </Stack>
  );
}
