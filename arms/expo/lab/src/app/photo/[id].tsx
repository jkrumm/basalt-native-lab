// P2 to P4 and P6: the photos side by side, one to a page, over the filmstrip.
import { FlashList, type FlashListRef } from '@shopify/flash-list';
import { router, Stack, useIsFocused, useLocalSearchParams } from 'expo-router';
import { SymbolView } from 'expo-symbols';
import { useCallback, useEffect, useRef, useState } from 'react';
import { Pressable, View } from 'react-native';
import { SharedTransitionBoundary } from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { useCSSVariable } from 'uniwind';

import type { Photo } from '../../core';
import { ORIGINAL, thumbUri, useVisiblePhotos } from '../../photos/catalogue';
import { Filmstrip } from '../../photos/filmstrip';
import { ZoomPhoto } from '../../photos/zoom';
import { react } from '../../port';

function HeaderButton({ testID, label, symbol, onPress }: { testID: string; label: string; symbol: 'xmark' | 'info.circle'; onPress: () => void }) {
  const tint = useCSSVariable('--color-ink-ink');

  return (
    <Pressable testID={testID} accessibilityRole="button" accessibilityLabel={label} className="size-9 items-center justify-center" onPress={onPress}>
      <SymbolView name={symbol} tintColor={String(tint)} size={22} />
    </Pressable>
  );
}

export default function Viewer() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const photos = useVisiblePhotos();
  const [index, setIndex] = useState(() => Math.max(0, photos.findIndex((photo) => photo.id === id)));
  const [area, setArea] = useState<{ width: number; height: number }>();
  const [zoomed, setZoomed] = useState(false);
  // SH7: a shared view mounted after its boundary turns active does not move, so the boundary waits for the page.
  const [placed, setPlaced] = useState(false);
  const onPlaced = useCallback(() => setPlaced(true), []);
  const focused = useIsFocused();
  const pages = useRef<FlashListRef<Photo>>(null);
  // The page the list stands on: a swipe has already moved it, the filmstrip has not.
  const page = useRef(index);
  const insets = useSafeAreaInsets();
  const photo = photos[index];

  // The push of this screen is the reaction to the tap that opened it.
  useEffect(() => react(), []);

  useEffect(() => {
    if (page.current === index) return;
    page.current = index;
    void pages.current?.scrollToIndex({ index, animated: false });
  }, [index]);

  const select = useCallback((next: number) => {
    react(() => {
      setZoomed(false);
      setIndex(next);
    });
  }, []);

  return (
    <SharedTransitionBoundary isActive={focused && placed}>
      <View testID="photos-viewer" className="flex-1 bg-surface-canvas" style={{ paddingBottom: insets.bottom }}>
        <Stack.Screen
          options={{
            title: photo?.title ?? 'Photo',
            headerLeft: () => <HeaderButton testID="photos-close" label="Close" symbol="xmark" onPress={() => router.back()} />,
            headerRight: () => (
              <HeaderButton
                testID="photos-info"
                label="Photo Info"
                symbol="info.circle"
                onPress={() => photo && router.push(`/info/${photo.id}`)}
              />
            ),
          }}
        />
        <View className="flex-1" onLayout={(event) => setArea(event.nativeEvent.layout)}>
          {area ? (
            <FlashList
              ref={pages}
              horizontal
              pagingEnabled
              scrollEnabled={!zoomed}
              data={photos}
              extraData={{ index, area }}
              keyExtractor={(item) => item.id}
              initialScrollIndex={index}
              showsHorizontalScrollIndicator={false}
              onMomentumScrollEnd={(event) => {
                const next = Math.round(event.nativeEvent.contentOffset.x / area.width);
                page.current = next;
                if (next !== index) select(next);
              }}
              renderItem={({ item, index: at }) => (
                <ZoomPhoto
                  key={item.id}
                  id={item.id}
                  uri={thumbUri(item.id, ORIGINAL)}
                  label={item.title}
                  width={area.width}
                  height={area.height}
                  current={at === index}
                  onZoomed={setZoomed}
                  onPlaced={onPlaced}
                />
              )}
            />
          ) : null}
        </View>
        <Filmstrip photos={photos} index={index} onSelect={select} />
      </View>
    </SharedTransitionBoundary>
  );
}
