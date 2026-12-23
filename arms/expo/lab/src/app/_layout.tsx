import { DarkTheme, DefaultTheme, Stack, ThemeProvider } from 'expo-router';
import { useUniwind } from 'uniwind';

import '../global.css';
import { PresentedSignal } from '../port';

export default function Root() {
  const { theme } = useUniwind();

  return (
    <ThemeProvider value={theme.startsWith('dark') ? DarkTheme : DefaultTheme}>
      <Stack screenOptions={{ headerShown: false }}>
        <Stack.Screen name="index" />
        <Stack.Screen name="(tabs)" />
        {/* SH5: the screen rows put their details in this group. */}
        <Stack.Screen
          name="(sheet)"
          options={{ presentation: 'formSheet', sheetAllowedDetents: [0.5, 1], sheetGrabberVisible: true }}
        />
      </Stack>
      <PresentedSignal />
    </ThemeProvider>
  );
}
