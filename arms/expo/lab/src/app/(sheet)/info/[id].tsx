// P6: author, licence and source link of one photo, in the SH5 sheet.
import { Stack, useLocalSearchParams } from 'expo-router';
import { useEffect } from 'react';
import { Linking, Pressable, ScrollView, Text, View } from 'react-native';

import { photoById } from '../../../photos/catalogue';
import { react } from '../../../port';

function Row({ label, value }: { label: string; value: string }) {
  return (
    <View className="gap-1">
      <Text className="text-xs text-ink-ink-muted">{label}</Text>
      <Text className="text-base text-ink-ink">{value}</Text>
    </View>
  );
}

function Link({ testID, label, url }: { testID: string; label: string; url: string }) {
  return (
    <Pressable testID={testID} accessibilityRole="link" onPress={() => react(() => void Linking.openURL(url))}>
      <Text className="text-base text-brand-brand">{label}</Text>
    </Pressable>
  );
}

export default function Info() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const photo = photoById(id);

  useEffect(() => react(), []);

  return (
    <ScrollView testID="info-content" contentInsetAdjustmentBehavior="automatic" contentContainerClassName="gap-4 p-6">
      <Stack.Screen options={{ title: photo?.title ?? 'Photo' }} />
      {photo ? (
        <>
          <Row label="Author" value={photo.author} />
          <Link testID="info-author" label="Author's page" url={photo.authorUrl} />
          <Row label="Licence" value={photo.licence} />
          <Link testID="info-licence" label="Licence text" url={photo.licence} />
          <Link testID="info-source" label="Source" url={photo.landingUrl} />
        </>
      ) : null}
    </ScrollView>
  );
}
