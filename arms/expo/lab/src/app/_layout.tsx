import { DarkTheme, DefaultTheme, Stack, ThemeProvider } from 'expo-router';
import { GestureHandlerRootView } from 'react-native-gesture-handler';
import { useCSSVariable, useUniwind } from 'uniwind';

import '../global.css';
import { PresentedSignal } from '../port';
import { watchSystem } from '../theme/settings';

watchSystem();

export default function Root() {
  const { theme } = useUniwind();
  const accent = useCSSVariable('--color-brand-brand-fill');
  const base = theme.startsWith('dark') ? DarkTheme : DefaultTheme;

  return (
    // The chart’s touch readout and the viewer’s zoom are gesture-handler gestures.
    <GestureHandlerRootView style={{ flex: 1 }}>
      <ThemeProvider value={{ ...base, colors: { ...base.colors, primary: String(accent) } }}>
        <Stack screenOptions={{ headerShown: false }}>
          <Stack.Screen name="index" />
          <Stack.Screen name="(tabs)" />
          {/* P2: the viewer covers the tabs. */}
          <Stack.Screen name="photo/[id]" options={{ presentation: 'fullScreenModal', headerShown: true }} />
          {/* SH5: the screen rows put their details in this group. */}
          <Stack.Screen
            name="(sheet)"
            options={{ presentation: 'formSheet', sheetAllowedDetents: [0.5, 1], sheetGrabberVisible: true }}
          />
        </Stack>
        <PresentedSignal />
      </ThemeProvider>
    </GestureHandlerRootView>
  );
}
