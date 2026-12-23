// The detail sheet the screen rows open (`router.push('/detail?title=…')`); they replace its body with their own routes.
import { Stack, useLocalSearchParams } from 'expo-router';
import { useEffect } from 'react';
import { View } from 'react-native';

import { react } from '../../port';

export default function Detail() {
  const { title } = useLocalSearchParams<{ title?: string }>();

  useEffect(() => react(), []);

  return (
    <View testID="detail-content" className="flex-1">
      <Stack.Screen options={{ title: title ?? 'Detail' }} />
    </View>
  );
}
