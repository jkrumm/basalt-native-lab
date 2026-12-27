import * as Notifications from 'expo-notifications';
import { DarkTheme, DefaultTheme, Stack, ThemeProvider, router } from 'expo-router';
import { useEffect } from 'react';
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

  // A tapped notification opens Due, over whatever is open; one that launched the app is app/index.tsx's.
  useEffect(() => {
    const subscription = Notifications.addNotificationResponseReceivedListener(() => {
      Notifications.clearLastNotificationResponse();
      if (router.canDismiss()) router.dismissAll();
      router.navigate('/due');
    });
    return () => subscription.remove();
  }, []);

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
