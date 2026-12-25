// P3: the strip under the viewer. The current photo sits in its middle; a drag scrubs, a tap jumps.
import { FlashList, type FlashListRef } from '@shopify/flash-list';
import { Image } from 'expo-image';
import { useCallback, useEffect, useRef } from 'react';
import { PixelRatio, Pressable, StyleSheet, useWindowDimensions, View, type NativeScrollEvent, type NativeSyntheticEvent } from 'react-native';
import Animated from 'react-native-reanimated';

import type { Photo } from '../core';
import { SELECT_ENTER, SELECT_EXIT } from './motion';
import { edge } from './thumbs';
import { useThumb } from './use-thumb';

const SIZE = 56;
const STEP = SIZE + 2;

function Thumb({ id }: { id: string }) {
  const uri = useThumb(id, edge(SIZE, PixelRatio.get()));
  return <Image source={uri} recyclingKey={id} contentFit="cover" style={{ flex: 1 }} />;
}

export function Filmstrip({ photos, index, onSelect }: { photos: Photo[]; index: number; onSelect: (index: number) => void }) {
  const list = useRef<FlashListRef<Photo>>(null);
  const scrubbing = useRef(false);
  const { width } = useWindowDimensions();

  const follow = useCallback(
    (animated: boolean) => {
      // A strip under the finger leads the viewer, it does not follow it.
      if (!scrubbing.current) list.current?.scrollToOffset({ offset: index * STEP, animated });
    },
    [index],
  );

  useEffect(() => follow(true), [follow]);

  const onScroll = (event: NativeSyntheticEvent<NativeScrollEvent>) => {
    if (!scrubbing.current) return;
    const at = Math.round(event.nativeEvent.contentOffset.x / STEP);
    const next = Math.min(Math.max(at, 0), photos.length - 1);
    if (next !== index) onSelect(next);
  };

  const stop = () => {
    scrubbing.current = false;
  };

  return (
    <View testID="photos-filmstrip" style={{ height: SIZE }}>
      <FlashList
        ref={list}
        horizontal
        data={photos}
        extraData={index}
        keyExtractor={(photo) => photo.id}
        showsHorizontalScrollIndicator={false}
        contentContainerStyle={{ paddingHorizontal: (width - SIZE) / 2 }}
        onLoad={() => follow(false)}
        onScroll={onScroll}
        scrollEventThrottle={16}
        onScrollBeginDrag={() => {
          scrubbing.current = true;
        }}
        onScrollEndDrag={(event) => {
          if (!event.nativeEvent.velocity?.x) stop();
        }}
        onMomentumScrollEnd={stop}
        renderItem={({ item, index: at }) => (
          <Pressable
            testID={`photos-filmstrip-${item.id}`}
            accessibilityRole="imagebutton"
            accessibilityLabel={item.title}
            accessibilityState={{ selected: at === index }}
            onPress={() => onSelect(at)}
            style={{ width: STEP, height: SIZE, paddingRight: STEP - SIZE }}
          >
            <Thumb id={item.id} />
            {/* SH6: the mark springs in and out with the selection. */}
            {at === index ? (
              <Animated.View entering={SELECT_ENTER} exiting={SELECT_EXIT} style={[StyleSheet.absoluteFill, { width: SIZE }]}>
                <View className="flex-1 border-2 border-brand-brand" />
              </Animated.View>
            ) : null}
          </Pressable>
        )}
      />
    </View>
  );
}
