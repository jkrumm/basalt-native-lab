import * as Notifications from 'expo-notifications';
import { Redirect } from 'expo-router';
import { useState } from 'react';

import { port } from '../port';

export default function Start() {
  // A launch from a tapped notification opens Due.
  const [screen] = useState(() => {
    if (!Notifications.getLastNotificationResponse()) return port.launch.goto ?? 'photos';
    Notifications.clearLastNotificationResponse();
    return 'due';
  });
  return <Redirect href={`/${screen}`} />;
}
