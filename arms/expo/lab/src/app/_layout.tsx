import { DarkTheme, DefaultTheme, Stack, ThemeProvider } from 'expo-router';
import { GestureHandlerRootView } from 'react-native-gesture-handler';
import { useUniwind } from 'uniwind';

import '../global.css';
import { PresentedSignal } from '../port';

export default function Root() {
  const { theme } = useUniwind();

  return (
    // The chart’s touch readout and the viewer’s zoom are gesture-handler gestures.
    <GestureHandlerRootView style={{ flex: 1 }}>
      <ThemeProvider value={theme.startsWith('dark') ? DarkTheme : DefaultTheme}>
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
